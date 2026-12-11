# Deploy AnomalyLog web to Google Cloud (App Engine + Cloud SQL)

Time: about 30 to 45 minutes, most of it waiting. Cost: the database is the only real
cost, roughly ten dollars a month for the smallest size (check the current price on the
Cloud SQL pricing page). New Google Cloud accounts usually get free trial credit.
Do everything in ONE Cloud Shell session. Use a personal Google account, not a school one.

## A. In the browser (console.cloud.google.com)

1. Sign in, accept the free trial / add billing (card).
2. Click the project picker at the top > New Project > name it `anomalylog` > Create.
3. Copy the **Project ID** (not the name). It looks like `anomalylog-123456`.
4. Make sure the new project is selected and billing is linked (menu > Billing).

## B. Open Cloud Shell and upload the code

1. Click the `>_` icon (Activate Cloud Shell) at the top right. Wait for the prompt.
2. Click the three dots in the Cloud Shell toolbar > Upload > pick `anomalylog-web.zip`.
3. Run:

```
cd ~ && unzip -o anomalylog-web.zip && cd anomalylog-web && ls
```

You should see `main.py`, `templates`, `requirements.txt`, `app.yaml.template`.

## C. Set your variables (edit the two quoted values)

Use a password of letters and numbers only, at least 16 characters. Write it down.

```
export PROJECT_ID="PASTE-YOUR-PROJECT-ID"
export DB_PASS="PickALongPasswordWithLettersAndNumbers1234"
export REGION="us-central1"
gcloud config set project $PROJECT_ID
```

## D. Turn on the services (1 to 2 minutes)

```
gcloud services enable appengine.googleapis.com sqladmin.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com
```

## E. Create the App Engine app (type Y if asked)

```
gcloud app create --region=us-central
```

## F. Create the database (takes 5 to 10 minutes, keep the tab open)

```
gcloud sql instances create anomalylog-db --database-version=POSTGRES_15 --edition=enterprise --tier=db-f1-micro --region=$REGION --storage-size=10 --no-backup --server-ca-mode=GOOGLE_MANAGED_INTERNAL_CA --root-password="$DB_PASS"
gcloud sql databases create anomalylog --instance=anomalylog-db
```

The database has a public address, but no network is authorized to reach it. The app
connects only through Google's authenticated connector, so the password alone is not enough
to get in.

## G. Let the app talk to the database

```
gcloud projects add-iam-policy-binding $PROJECT_ID --member="serviceAccount:${PROJECT_ID}@appspot.gserviceaccount.com" --role="roles/cloudsql.client" --condition=None
gcloud projects add-iam-policy-binding $PROJECT_ID --member="serviceAccount:${PROJECT_ID}@appspot.gserviceaccount.com" --role="roles/storage.admin" --condition=None
```

## H. Create app.yaml with your real values, then check it

```
export INSTANCE_CONNECTION_NAME="$PROJECT_ID:$REGION:anomalylog-db"
export SECRET_KEY=$(openssl rand -hex 16)
sed -e "s|__INSTANCE_CONNECTION_NAME__|$INSTANCE_CONNECTION_NAME|" -e "s|__DB_PASS__|$DB_PASS|" -e "s|__SECRET_KEY__|$SECRET_KEY|" app.yaml.template > app.yaml
cat app.yaml
```

Check that no `__SOMETHING__` placeholders are left.

## I. Deploy (3 to 6 minutes)

```
gcloud app deploy --quiet
gcloud app describe --format="value(defaultHostname)"
```

The second command prints your site's address. Your URL is `https://` plus that text.
Open it. The first page load can take 10 to 20 seconds while the app starts and creates the
tables. Then add an anomaly and run the report.

## If something fails

- **"Permission denied" / "invalid bucket" / "Cloud build failed" on deploy.** New projects
  sometimes give the default account too few permissions. Run this, then repeat step I:
  ```
  gcloud projects add-iam-policy-binding $PROJECT_ID --member="serviceAccount:${PROJECT_ID}@appspot.gserviceaccount.com" --role="roles/editor" --condition=None
  ```
- **"runtime python312 not supported".** Edit app.yaml (`nano app.yaml`), change
  `python312` to `python313`, then repeat step I.
- **`--server-ca-mode` flag rejected.** Remove only that flag from the command in step F.
- **Site shows "Internal Server Error".** See why with `gcloud app logs tail -s default`
  (press Ctrl+C to stop), then send me the last lines.
- **Cloud Shell was closed or reset.** Reopen it, run step C again with the same values,
  then `cd ~/anomalylog-web` and continue from the step you were on.

## For your video

Show these three things: (1) your site's URL working in the browser, (2) the Cloud SQL
page (menu > SQL) showing the `anomalylog-db` instance, (3) the App Engine page
(menu > App Engine > Versions) showing the deployed app.

## Cleanup (after 12/23, so billing stops)

Simplest: delete the whole project. Menu > IAM & Admin > Settings > Shut down. Or run:

```
gcloud projects delete $PROJECT_ID
```
