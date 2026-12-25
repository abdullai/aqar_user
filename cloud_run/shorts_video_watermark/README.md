# Shorts moving-watermark export

This Cloud Run service creates an MP4 with a server-rendered, moving
"Mawthuq Line" watermark. It does not store the source or output after the
request. The Flutter client only exposes the video-download option when the
service URL is configured at build time.

## Safety limits

- Requires a valid Supabase user access token for every export.
- Accepts source objects only from the configured Supabase project's public
  `property-videos` bucket; redirects must remain on the same project host and
  bucket.
- Limits source and output files to 64 MiB and clips to 120 seconds.
- Limits each authenticated user to three exports per minute per instance.
- Keeps temporary files in the container's ephemeral directory and removes
  them after processing.
- Does not log access tokens, source URLs, listing codes or video content.

Cloud Run allows unauthenticated HTTP invocation so the Flutter client can
call the endpoint directly; the handler independently verifies the Supabase
bearer token. Keep the service's Cloud Run ingress public only if this
application-level authentication remains enabled.

## Deployment

The repository workflow `Deploy Shorts Video Watermark to Cloud Run` requires:

- Repository variables `GCP_PROJECT_ID` and `GCP_CLOUD_RUN_REGION`.
- GitHub OIDC secrets `GCP_WIF_PROVIDER` and
  `GCP_DEPLOYER_SERVICE_ACCOUNT`. Grant the deployer only the permissions
  needed for Cloud Run, Cloud Build, and service-account act-as.
- Existing `SUPABASE_URL` and `SUPABASE_ANON_KEY` repository secrets.
- Cloud Build, Artifact Registry, and Cloud Run APIs enabled and billing
  configured in the selected GCP project. Cloud Run may incur charges.

Run the workflow manually and confirm `/healthz` returns HTTP 200. Copy the
reported service URL into the repository variable
`SHORTS_VIDEO_WATERMARK_URL` (the service root URL without a path), then run
the Flutter web deployment workflow.
The web deployment fails closed if that URL is not configured, so the app
cannot ship with a visible-but-nonfunctional video-download action.

## Local checks

Run `npm test` from this directory. A complete media-encoding smoke test
requires the same FFmpeg build and an isolated test video; do not run it
against production media or enable real payment/notification integrations.
