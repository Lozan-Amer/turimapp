#!/usr/bin/env bash
# AI-assisted (Claude), TUR-25. Needs human review.
#
# Saves the Brevo key and the sender address for the server. Run it in Cloud Shell, after
# setup-google-cloud.sh:
#   bash setup-email.sh PROJECT_ID
# Run it again to replace them.
set -euo pipefail

PROJECT="${1:?Usage: bash setup-email.sh PROJECT_ID}"
SERVER="turimapp-server@$PROJECT.iam.gserviceaccount.com"

export CLOUDSDK_CORE_PROJECT="$PROJECT"
export CLOUDSDK_CORE_DISABLE_PROMPTS=1

save() {
  local name="$1" value="$2"
  if ! gcloud secrets describe "$name" > /dev/null 2>&1; then
    gcloud secrets create "$name" --replication-policy=automatic
  fi
  gcloud secrets add-iam-policy-binding "$name" \
    --member="serviceAccount:$SERVER" --role=roles/secretmanager.secretAccessor > /dev/null
  printf %s "$value" | gcloud secrets versions add "$name" --data-file=-
}

read -rp "The sender address that you verified in Brevo: " sender
if [[ "$sender" != *?@?*.?* || "$sender" == *[[:space:]]* ]]; then
  echo "This is not an email address. Nothing was saved. Run the script again." >&2
  exit 1
fi
read -rsp "Paste the Brevo API key (it stays hidden): " key
echo
# An SMTP key starts with xsmtpsib- and does not work here.
if [[ "$key" != xkeysib-* ]]; then
  echo "An API key starts with xkeysib-. Nothing was saved. Run the script again." >&2
  exit 1
fi

save MAIL_FROM "$sender"
save BREVO_API_KEY "$key"

cat << DONE

Done. Now turn email on in GitHub (Settings > Secrets and variables > Actions > Variables):
  EMAIL_ENABLED  true
Then open the last CI run on main and choose "Re-run all jobs", so that the server is deployed again
with the new values.
DONE
