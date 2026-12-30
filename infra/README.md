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

## Email (TUR-25)

Until this is done the app works as usual and sends no email.

1. Open a free account in [Brevo](https://www.brevo.com). Under Settings > Senders, Domains, IPs,
   add a sender and verify it with the code that arrives.
2. Under Settings > SMTP & API > API Keys & MCP, generate an API key. Brevo shows it only once.
3. In Cloud Shell, upload `setup-email.sh` and run `bash setup-email.sh PROJECT_ID`. It asks for the
   sender address and the key.
4. In GitHub, add the variable `EMAIL_ENABLED` with the value `true`. Then open the last CI run on `main`
   and choose "Re-run all jobs". The deployment that follows it turns email on.
5. In Brevo, under Settings > Security > Authorized IPs, make sure that blocking is off for API keys.
   Cloud Run has no fixed address. Brevo can turn blocking on by itself, and then emails stop.

When an email is not sent, the reason is in the logs of `turimapp-server` in Cloud Run. The free plan
sends 300 emails a day. Without a domain of our own, Brevo replaces the sender address with one of
its own, so a first email may land in spam. Brevo turns off a key that was not used for 90 days.

## Reminders (TUR-26)

Needs the email above, and a server that was deployed with `POST /reminders`.

In Cloud Shell, upload `setup-reminders.sh` and run `bash setup-reminders.sh PROJECT_ID`. It creates one
job in Google Cloud Scheduler, which calls the server every evening at 20:00 in Israel, in summer and
in winter. The script prints a command that sends the reminders right away, for a test or a demo.

If reminders do not arrive, look at the job `turimapp-reminders` under Cloud Scheduler, and then at the
logs of `turimapp-server`.

## Keeping the server awake (TUR-30)

Google may stop a server that nobody called for 15 minutes. Waking it up took 7 seconds in one
measurement and 47 in another, and the app gives up after 15.

In Cloud Shell, run this after the script is on `main`:

    curl -fsSL https://raw.githubusercontent.com/Lozan-Amer/turimapp/main/infra/setup-keep-awake.sh | bash -s PROJECT_ID

It creates the job `turimapp-keep-awake`, which opens `/health` every 10 minutes. Google does not promise
to keep the server, so a slow first visit is still possible, for example after a deployment.

## Secrets

This repository is public. The secrets are the database address and the Brevo key. They stay in Google
Secret Manager, with the sender address, and only the server's account can read them. GitHub signs in to Google with a short-lived identity, so
there is no key to store or leak. The Firebase client settings are not secret: every visitor's
browser receives them.

To replace the database address, add a version and then re-run the deployment:

    gcloud secrets versions add DATABASE_URL --data-file=-

## Cost

The server can sleep when nobody calls it, never runs more than one copy, and only the last two versions
are kept. The first visit after a sleep takes longer, so sign in a few minutes before a demo.

Google gives each billing account three scheduler jobs for free, and we use two.

Without an upgrade, the server stops when the free trial ends.
