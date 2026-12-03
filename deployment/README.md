# Deployment configuration

These Compose files run the existing published DevSync images. They do not build images and do not change application source code.

- `application/`: backend, frontend, chat and one-shot migration.
- `database/`: MongoDB 7 and Redis 7 on the dedicated database EC2.

## Application EC2

The app instance role can read only the `app-config/*` prefix in the existing private S3 bucket. Upload the real application environment file to `s3://BUCKET/app-config/staging.env`; never commit it.

Run `bash deployment/application/deploy.sh BUCKET_NAME` through SSM on each app EC2 instance. The script retrieves the protected environment file, downloads the RDS CA bundle and pinned Compose file, runs the migration container, then starts the existing app containers.

## Database EC2

Create the real database `.env` on the database EC2 through SSM with root ownership and mode 0600. Do not store it in Git.

After the Terraform-created MongoDB EBS volume is attached, run `bash deployment/database/mount-mongodb-data.sh vol-xxxxxxxx` once for a newly created blank volume. The script formats a blank volume as XFS and mounts it by UUID at `/data/mongodb`. Never run filesystem creation against a volume that already contains MongoDB data.

Then run `bash deployment/database/deploy.sh` through SSM. It refuses to start MongoDB unless the EBS filesystem is mounted.

## Validation and safety

Use the matching `.env.example` only as a template. Never commit real `.env` files. Validate both Compose files with `docker compose config` before deployment. All commands above are deployment operations; Terraform provisioning and lifecycle automation are separate steps.
