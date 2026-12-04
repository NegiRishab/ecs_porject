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
```

The networking directory is the Terraform root module. It owns the VPC/ALB and ECS resources together so the ECS resources can reference the network IDs directly and share one state.

## Current build status

- [x] Terraform networking foundation created and applied
- [x] ECS cluster and task execution role defined in Terraform
- [x] CloudWatch log groups and Service Connect namespace defined
- [x] Backend, chat, frontend and migration task definitions defined
- [ ] Configure SecureString parameter ARNs for application secrets
- [ ] Confirm frontend Nginx proxy routes and application health-check paths
- [ ] Add ALB target groups/listener rules and Fargate ECS services
- [ ] Add database EC2 and RDS ingress rules from the ECS task security group
- [ ] Run migration task and validate the complete application
- [ ] Practice scaling, deployments, logs and troubleshooting

## Secrets and state

- Never commit real `.env` files, credentials, private keys or Terraform state.
- Task definitions accept references to existing SSM Parameter Store `SecureString` parameters; secret values are not placed in the Terraform source.
- Terraform state can contain sensitive infrastructure metadata. Keep it private and use encrypted remote state before collaborating or storing it centrally.
- The execution role receives read permission only for the parameter ARNs supplied to the module.

## Region and cost

The practice region is `ap-southeast-2` (Sydney). NAT Gateway, ALB, Fargate tasks, CloudWatch logs and other AWS resources can incur charges. Destroy or stop resources when not using the environment, while preserving any resources/data you still need.
