# Combined Startup Health Gate

## Goal

Allow the combined container to start `futu-mcp` when OpenD's operational REST
service is healthy, even if the stricter `/readyz` stock-list condition remains
unavailable.

## Design

- Change the default `OPEND_HEALTH_URL` in `script/entrypoint-all.sh` from
  `/readyz` to `/health`.
- Change the Docker Compose healthcheck to probe `/health` by default.
- Keep `OPEND_HEALTH_URL` as an override so deployments that require strict
  stock-list readiness can continue using `/readyz`.
- Keep the internal REST port at `22222`; external port mappings are unchanged.

## Verification

- Validate the shell script with `sh -n`.
- Render the Compose configuration and confirm the healthcheck targets
  `/health`.
- Confirm the diff is limited to the health-gate behavior and this design
  record.
