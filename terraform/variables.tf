variable "use_emulator" {
  description = "Point the AWS provider at the local AWS Emulator instead of real AWS."
  type        = bool
  default     = false
}

variable "region" {
  description = "AWS region for every resource."
  type        = string
  default     = "us-east-1"
}

variable "student_id" {
  description = "Student ID in lowercase, letters and digits only."
  type        = string
  default     = "altsoebar0260348"
}

variable "github_repo" {
  description = "GitHub repository (owner/name) allowed to assume the GitHub Actions role."
  type        = string
  default     = "Toluwani-1234/project-bedrock"
}

variable "budget_email" {
  description = "Email address for the bedrock-budget alert. Set it in terraform.tfvars (not committed) or TF_VAR_budget_email."
  type        = string
  default     = null
}

variable "services" {
  description = "The 11 Online Boutique services, one ECR repository each."
  type        = list(string)
  default = [
    "adservice",
    "cartservice",
    "checkoutservice",
    "currencyservice",
    "emailservice",
    "frontend",
    "loadgenerator",
    "paymentservice",
    "productcatalogservice",
    "recommendationservice",
    "shippingservice",
  ]
}

variable "github_repo_immutable" {
  description = "Repository in GitHub immutable OIDC subject form (owner@id/repo@id)."
  type        = string
  default     = "Toluwani-1234@111239640/project-bedrock@1501667102"
}

variable "github_repo_immutable" {
  description = "Repository in GitHub immutable OIDC subject form (owner@id/repo@id)."
  type        = string
  default     = "Toluwani-1234@111239640/project-bedrock@1501667102"
}
