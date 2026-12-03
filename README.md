# DevSync on Amazon ECS Fargate

A hands-on AWS learning project to understand how Amazon ECS with AWS Fargate runs containerized applications without managing EC2 worker instances.

## Learning goals

- Compare ECS Fargate with self-managed EC2 and Docker Compose.
- Understand VPC networking, task ENIs, security groups, private subnets, NAT, and load balancing.
- Create the network foundation with Terraform.
- Create ECS cluster, IAM roles, task definitions, and Fargate services manually in the AWS Console.
- Deploy the existing DevSync container images without changing application code or rebuilding images.
- Learn service health, scaling, deployments, logs, and troubleshooting.

## Architecture approach

Terraform will provision the networking foundation and Application Load Balancer. ECS resources will be created manually in the AWS Console for learning purposes.

Planned foundation:

- VPC across two Availability Zones
- Two public and two private subnets
- Internet Gateway and route tables
- One NAT Gateway for this practice environment (cost-saving, but not highly available)
- ALB security group and ECS task security group
- Internet-facing Application Load Balancer

Manual ECS work:

- ECS cluster
- Task execution IAM role and task role (only required permissions)
- Task definitions using Fargate and `awsvpc`
- Fargate services in private subnets
- ALB target groups and listeners after container ports and health checks are verified

## Application containers

Existing images to reuse:

- `ankit42098/devsync-main` — backend
- `ankit42098/devsync-chat` — chat/WebSocket service
- `ankit42098/devsync-frontend` — frontend

No application source-code changes or image rebuilds are planned.

## Repository layout

```text
terraform/
  networking/
    versions.tf
    variables.tf
    main.tf
    outputs.tf
    terraform.tfvars.example
    .gitignore
```

## Current status

- [x] Repository created
- [ ] Verify existing AWS resources and account/region state
- [ ] Confirm application container ports and health-check paths
- [ ] Build and validate Terraform networking foundation
- [ ] Apply VPC, subnets, routes, NAT, security groups, and ALB
- [ ] Create ECS cluster and IAM roles in the Console
- [ ] Register task definitions and deploy Fargate services
- [ ] Connect services to ALB and test the application
- [ ] Practice scaling, deployments, logs, and troubleshooting

## Region and cost notes

The practice region is `ap-southeast-2` (Sydney). AWS resources such as NAT Gateway and ALB incur charges while provisioned. Use the project only when needed and destroy resources when finished. A single NAT Gateway reduces cost but is not a highly available production design.

## Important safety rules

- Never commit `.env`, credentials, private keys, or Terraform state files.
- Keep database services outside the first Fargate migration until their current state and connectivity are verified.
- Verify actual container ports and health-check endpoints before creating target groups or ECS services.
