output "runner_project_id" {
  description = "Runner project ID"
  value       = google_project.runner.project_id
}

output "runner_project_number" {
  description = "Runner project number"
  value       = google_project.runner.number
}

output "runner_instance_name" {
  description = "Compute Engine instance name"
  value       = google_compute_instance.runner.name
}

output "runner_instance_zone" {
  description = "Compute Engine instance zone"
  value       = google_compute_instance.runner.zone
}

output "runner_instance_internal_ip" {
  description = "Runner instance internal IP"
  value       = google_compute_instance.runner.network_interface[0].network_ip
}

output "runner_instance_external_ip" {
  description = "Runner instance external IP"
  value       = google_compute_address.runner_ip.address
}

output "runner_service_account_email" {
  description = "Service account email for runner"
  value       = google_service_account.github_runner.email
}

output "runner_network_id" {
  description = "VPC network ID"
  value       = google_compute_network.runner_network.id
}

output "next_steps" {
  description = "Next steps for configuring GitHub runner"
  value = {
    step_1 = "Obtain GitHub PAT (Fine-grained, repo scope) and store in Google Secret Manager"
    step_2 = "SSH into runner instance: ssh -i ~/.ssh/key admin@${google_compute_address.runner_ip.address}"
    step_3 = "Download and install GitHub Actions runner: curl -o actions-runner-linux-arm64-latest.tar.gz https://github.com/actions/runner/releases/download/v2.x.x/actions-runner-linux-arm64-latest.tar.gz"
    step_4 = "Configure runner: ./config.sh --url https://github.com/darkmothcreative --token [TOKEN]"
    step_5 = "Start runner: ./run.sh (or install as service: sudo ./svc.sh install)"
  }
}
