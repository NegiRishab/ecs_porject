# DevSync on Amazon ECS Fargate

A hands-on AWS learning project that deploys the existing DevSync containers on Amazon ECS with AWS Fargate.

## Learning goals

- Understand ECS clusters, task definitions, tasks, services and Fargate.
- Understand task ENIs, private subnets, security groups, NAT and ALB routing.
- Deploy existing immutable application images without changing application code or rebuilding images.
- Learn Service Connect, CloudWatch logs, health checks, scaling and troubleshooting.

## Architecture

Terraform manages the networking foundation and ECS infrastructure in the same root module at `terraform/networking`.

- VPC `10.30.0.0/16` across two Availability Zones
- Two public and two private subnets
- Internet Gateway, route tables and one NAT Gateway for this practice environment
- Internet-facing Application Load Balancer
- ECS Fargate tasks in private subnets (no public IPs)
- ECS Service Connect for internal backend/chat communication
- MongoDB and Redis remain on the separate database EC2
- PostgreSQL remains on Amazon RDS

The single NAT Gateway is a cost-saving practice design, not a highly available production design.

## Application workloads

Existing pinned Docker Hub images are reused:

- `ankit42098/devsync-main` — backend (TCP 5000)
- `ankit42098/devsync-chat` — chat/WebSocket (TCP 4000)
- `ankit42098/devsync-frontend` — Nginx frontend (TCP 8080)
- `ankit42098/devsync-backend-migrate` — one-shot TypeORM migration

No application source-code changes or image rebuilds are planned.

## Terraform layout

```text
terraform/
  networking/
    versions.tf
    variables.tf
    main.tf
    outputs.tf
    terraform.tfvars.example
    ecs.tf
    ecs-variables.tf
    ecs-outputs.tf
    .env                 # local only; ignored by Git
```

The networking directory is the Terraform root module. It owns the VPC/ALB and ECS resources together so the ECS resources can reference the network IDs directly and share one state.

## Environment configuration

- Place the real application environment file at `terraform/networking/.env` before running Terraform.
- Terraform parses this local KEY=value file and creates/updates one AWS Secrets Manager secret named `devsync`.
- Terraform derives `REDIS_URL` and `MONGO_URI` using the same values used by the existing Compose configuration.
- Terraform overrides `FRONTEND_URL` and `PUBLIC_FRONTEND_URL` with the current ALB DNS name.
- ECS task definitions extract only the JSON keys required by each container from the shared secret.
- The frontend image's `VITE_API_URL` and `VITE_CHAT_URL` are baked into the existing image and are not runtime variables.

**Important:** Terraform state contains the secret payload in plaintext internally, even though Terraform marks the provider field sensitive. Keep state private and encrypted, restrict access, and never commit the local `.env` file. Do not put real credentials in `terraform.tfvars` or Git.

The migration and backend Compose definitions require the RDS CA bundle at `/etc/ssl/certs/rds-global-bundle.pem`. The ECS task definitions still need a delivery mechanism for that certificate before those workloads can run successfully.

## Current build status

- [x] Terraform networking foundation created and applied
- [x] ECS cluster and task execution role defined in Terraform
- [x] CloudWatch log groups and Service Connect namespace defined
- [x] Backend, chat, frontend and migration task definitions defined
- [x] Single Secrets Manager secret managed from the local .env file
- [ ] Provide the RDS CA bundle inside backend and migration containers
- [ ] Confirm frontend Nginx proxy routes and application health-check paths
- [ ] Add ALB target groups/listener rules and Fargate ECS services
- [ ] Configure Service Connect aliases for backend/chat communication
- [ ] Add database EC2 and RDS ingress rules from the ECS task security group
- [ ] Run migration task and validate the complete application
- [ ] Practice scaling, deployments, logs and troubleshooting

## Region and cost

The practice region is `ap-southeast-2` (Sydney). NAT Gateway, ALB, Fargate tasks, CloudWatch logs and other AWS resources can incur charges. Destroy or stop resources when not using the environment, while preserving any resources/data you still need.
