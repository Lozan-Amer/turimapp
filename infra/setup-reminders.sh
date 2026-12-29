#!/usr/bin/env bash
# AI-assisted (Claude), TUR-26. Needs human review.
#
# Makes Google Cloud Scheduler call the server every evening at 20:00 in Israel, and the server
# reminds everyone who has an appointment tomorrow. Run it in Cloud Shell, after the server with
# POST /reminders was deployed:
#   bash setup-reminders.sh PROJECT_ID
# Running it again is safe: it updates the same job.
set -euo pipefail

PROJECT="${1:?Usage: bash setup-reminders.sh PROJECT_ID}"
REGION="europe-west1"
JOB="turimapp-reminders"
# This account has no permissions. It only proves to the server that the call is ours.
# Its name and the audience are also in server/app/reminders.py.
CALLER="turimapp-scheduler@$PROJECT.iam.gserviceaccount.com"
AUDIENCE="turimapp-reminders"

export CLOUDSDK_CORE_PROJECT="$PROJECT"
export CLOUDSDK_CORE_DISABLE_PROMPTS=1

exists() { "$@" > /dev/null 2>&1; }

echo "1/3 Finding the server"
gcloud services enable cloudscheduler.googleapis.com
url="$(gcloud run services describe turimapp-server --region="$REGION" --format='value(status.url)')"
# Without a token, a server that knows the reminders answers 401. An older one answers 404.
code="$(curl --silent --output /dev/null --max-time 60 --write-out '%{http_code}' --request POST "$url/reminders" || true)"
if [[ "$code" != "401" ]]; then
  echo "The server answered $code and not 401, so it does not have the reminders yet." >&2
  echo "Wait for the deployment after the merge to finish, and run the script again." >&2
  exit 1
fi

echo "2/3 The account of the scheduler"
exists gcloud iam service-accounts describe "$CALLER" ||
  gcloud iam service-accounts create turimapp-scheduler --display-name="Asks the server to send reminders"

echo "3/3 The job, every evening at 20:00"
action=create
if exists gcloud scheduler jobs describe "$JOB" --location="$REGION"; then action=update; fi
# After an error it tries again up to 5 times, within about 15 minutes. The server remembers whom
# it already reminded. A new account can take a few seconds to be known everywhere.
for try in 1 2 3 4 5; do
  if gcloud scheduler jobs "$action" http "$JOB" --location="$REGION" \
    --schedule="0 20 * * *" --time-zone="Asia/Jerusalem" \
    --uri="$url/reminders" --http-method=post \
    --oidc-service-account-email="$CALLER" --oidc-token-audience="$AUDIENCE" \
    --attempt-deadline=60s --max-retry-attempts=5 --min-backoff=30s > /dev/null; then
    break
  fi
  if [[ "$try" == 5 ]]; then exit 1; fi
  echo "  not ready yet, trying again ($try of 5)"
  sleep 10
done

cat << DONE

Done. The reminders go out every evening at 20:00.
To send the reminders for tomorrow right now, for a test or a demo (these are real emails):
  gcloud scheduler jobs run $JOB --location=$REGION --project=$PROJECT
DONE
