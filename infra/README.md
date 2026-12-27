# Environments and deployment

| Environment | Where it runs | Database (Neon branch) | Updated |
|---|---|---|---|
| Development | on your computer | `dev` | when you run it |
| Test | Cloud Run (server) and Firebase Hosting (client) | `test` | by itself, after a merge to `main` that passed CI |

If a check fails on `main`, nothing is deployed and the previous version keeps running.

## First time

You need a Google Cloud project with a billing account. A Firebase project is one, once it is on the
Blaze plan.

1. During the Google Cloud free trial there is nothing to set here. After an upgrade to a paid
   account, set a budget alert under Billing in the Google Cloud console.
2. Open [Cloud Shell](https://shell.cloud.google.com), upload `setup-google-cloud.sh` and run
   `bash setup-google-cloud.sh PROJECT_ID`. It asks for the connection string of the `test` branch.
3. Add the three variables that the script prints to GitHub. Until then, the deployment is skipped.
4. In GitHub, open the last CI run on `main` and choose "Re-run all jobs". When it passes, the
   deployment starts. The address appears on the run page: `https://PROJECT_ID.web.app`.

## Secrets

This repository is public. The only secret is the database address. It stays in Google Secret Manager
and only the server's account can read it. GitHub signs in to Google with a short-lived identity, so
there is no key to store or leak. The Firebase client settings are not secret: every visitor's
browser receives them.

To replace the database address, add a version and then re-run the deployment:

    gcloud secrets versions add DATABASE_URL --data-file=-

## Cost

The server sleeps when nobody uses it, never runs more than one copy, and only the last two versions
are kept. The first visit after a break takes longer, so open the site a minute before a demo.

Without an upgrade, the server stops when the free trial ends.
