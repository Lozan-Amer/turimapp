#!/usr/bin/env bash
# AI-assisted (Claude), TUR-30. Needs human review.
#
# Makes Google Cloud Scheduler open the health page of the server every 10 minutes, so the server
# stays awake. Google may stop a server that nobody called for 15 minutes, and waking it up took
# between 7 and 47 seconds, while the app gives up after 15. Run it in Cloud Shell:
#   bash setup-keep-awake.sh PROJECT_ID
# Running it again is safe: it updates the same job.
set -euo pipefail

PROJECT="${1:?Usage: bash setup-keep-awake.sh PROJECT_ID}"
REGION="europe-west1"
JOB="turimapp-keep-awake"

export CLOUDSDK_CORE_PROJECT="$PROJECT"
export CLOUDSDK_CORE_DISABLE_PROMPTS=1

echo "1/2 Finding the server"
gcloud services enable cloudscheduler.googleapis.com
url="$(gcloud run services describe turimapp-server --region="$REGION" --format='value(status.url)')"
# The server may be asleep now, so give it time to wake up.
curl --fail --silent --show-error --output /dev/null --max-time 120 "$url/health"

echo "2/2 The job, every 10 minutes"
action=create
if gcloud scheduler jobs describe "$JOB" --location="$REGION" > /dev/null 2>&1; then action=update; fi
# The health page is public and does not use the database, so the database can still sleep.
gcloud scheduler jobs "$action" http "$JOB" --location="$REGION" \
  --schedule="*/10 * * * *" --time-zone="Asia/Jerusalem" \
  --uri="$url/health" --http-method=get --attempt-deadline=120s > /dev/null

cat << DONE

Done. The server gets a call every 10 minutes.
To stop it:
  gcloud scheduler jobs delete $JOB --location=$REGION --project=$PROJECT
DONE
