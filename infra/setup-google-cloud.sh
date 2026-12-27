#!/usr/bin/env bash
# AI-assisted (Claude), TUR-11. Needs human review.
#
# Prepares the Google Cloud project for .github/workflows/deploy.yml. Run it once, in Cloud Shell:
#   bash setup-google-cloud.sh PROJECT_ID
# Running it again is safe: it skips what already exists.
set -euo pipefail

PROJECT="${1:?Usage: bash setup-google-cloud.sh PROJECT_ID}"
REPO="Lozan-Amer/turimapp" # the only repository that may deploy
REGION="europe-west1"
DEPLOYER="github-deploy@$PROJECT.iam.gserviceaccount.com"
SERVER="turimapp-server@$PROJECT.iam.gserviceaccount.com"

export CLOUDSDK_CORE_PROJECT="$PROJECT"
export CLOUDSDK_CORE_DISABLE_PROMPTS=1

exists() { "$@" > /dev/null 2>&1; }

# A new account can take a few seconds to be known everywhere
retry() {
  local try
  for try in 1 2 3 4 5; do
    "$@" > /dev/null && return
    echo "  not ready yet, trying again ($try of 5)"
    sleep 10
  done
  return 1
}

if [[ "$(gcloud billing projects describe "$PROJECT" --format='value(billingEnabled)')" != "True" ]]; then
  echo "Project $PROJECT has no billing account. Upgrade it to Blaze in the Firebase console first." >&2
  exit 1
fi
NUMBER="$(gcloud projects describe "$PROJECT" --format='value(projectNumber)')"

echo "1/5 Turning on the services"
gcloud services enable run.googleapis.com artifactregistry.googleapis.com \
  secretmanager.googleapis.com iamcredentials.googleapis.com sts.googleapis.com \
  firebasehosting.googleapis.com

echo "2/5 A place for the server versions, which keeps only the last two"
exists gcloud artifacts repositories describe turimapp --location="$REGION" ||
  gcloud artifacts repositories create turimapp --location="$REGION" --repository-format=docker
policy="$(mktemp)"
cat > "$policy" << 'JSON'
[
  {"name": "keep-last-two", "action": {"type": "Keep"}, "mostRecentVersions": {"keepCount": 2}},
  {"name": "delete-old", "action": {"type": "Delete"}, "condition": {"tagState": "any", "olderThan": "1d"}}
]
JSON
gcloud artifacts repositories set-cleanup-policies turimapp --location="$REGION" \
  --policy="$policy" --no-dry-run > /dev/null
rm "$policy"

echo "3/5 Two accounts: one that deploys, and one that the server runs as"
exists gcloud iam service-accounts describe "$DEPLOYER" ||
  gcloud iam service-accounts create github-deploy --display-name="Deploys from GitHub"
exists gcloud iam service-accounts describe "$SERVER" ||
  gcloud iam service-accounts create turimapp-server --display-name="Runs the TurimApp server"
for role in run.admin firebasehosting.admin serviceusage.apiKeysViewer; do
  retry gcloud projects add-iam-policy-binding "$PROJECT" \
    --member="serviceAccount:$DEPLOYER" --role="roles/$role" --condition=None
done
retry gcloud artifacts repositories add-iam-policy-binding turimapp --location="$REGION" \
  --member="serviceAccount:$DEPLOYER" --role=roles/artifactregistry.writer
retry gcloud iam service-accounts add-iam-policy-binding "$SERVER" \
  --member="serviceAccount:$DEPLOYER" --role=roles/iam.serviceAccountUser

echo "4/5 Letting GitHub in without a key, only from the main branch of $REPO"
exists gcloud iam workload-identity-pools describe github --location=global ||
  gcloud iam workload-identity-pools create github --location=global --display-name="GitHub"
exists gcloud iam workload-identity-pools providers describe turimapp \
  --location=global --workload-identity-pool=github ||
  gcloud iam workload-identity-pools providers create-oidc turimapp \
    --location=global --workload-identity-pool=github \
    --issuer-uri="https://token.actions.githubusercontent.com" \
    --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository" \
    --attribute-condition="assertion.repository == '$REPO' && assertion.ref == 'refs/heads/main'"
retry gcloud iam service-accounts add-iam-policy-binding "$DEPLOYER" \
  --member="principalSet://iam.googleapis.com/projects/$NUMBER/locations/global/workloadIdentityPools/github/attribute.repository/$REPO" \
  --role=roles/iam.workloadIdentityUser

echo "5/5 The database address"
if ! exists gcloud secrets describe DATABASE_URL; then
  gcloud secrets create DATABASE_URL --replication-policy=automatic
fi
retry gcloud secrets add-iam-policy-binding DATABASE_URL \
  --member="serviceAccount:$SERVER" --role=roles/secretmanager.secretAccessor
if [[ -z "$(gcloud secrets versions list DATABASE_URL --filter='state=ENABLED' --format='value(name)' --limit=1)" ]]; then
  read -rsp "Paste the connection string of the 'test' branch in Neon (it stays hidden): " url
  echo
  if [[ "$url" != postgresql://* ]]; then
    echo "It should start with postgresql://. Nothing was saved. Run the script again." >&2
    exit 1
  fi
  printf %s "$url" | gcloud secrets versions add DATABASE_URL --data-file=-
fi

cat << DONE

Done. Add these variables in GitHub (Settings > Secrets and variables > Actions > Variables):
  GCP_PROJECT_ID          $PROJECT
  GCP_PROJECT_NUMBER      $NUMBER
  FIREBASE_CLIENT_CONFIG  the whole content of client/config/dev.json
DONE
