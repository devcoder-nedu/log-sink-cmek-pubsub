resource "google_project_service_identity" "pubsub_sa" {
  provider = google-beta
  service  = "pubsub.googleapis.com"
}

resource "google_kms_key_ring" "keyring" {
  name     = "keyring-for-log-sink-cmek-pubsub"
  location = "us"
}

resource "google_kms_crypto_key" "crypto-key-for-bucket" {
  name            = "crypto-key-for-bucket"
  key_ring        = google_kms_key_ring.keyring.id
  rotation_period = "7776000s"

}

resource "google_kms_crypto_key_iam_binding" "crypto_key_binding" {
  crypto_key_id = google_kms_crypto_key.crypto-key-for-bucket.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"

  members = [
    "serviceAccount:${data.google_storage_project_service_account.gcs_account.email_address}",
    "serviceAccount:${google_project_service_identity.pubsub_sa.email}",
  ]
}

resource "google_storage_bucket" "logs_archive_cmek_bucket" {
  name          = "cmek-pubsub-logs-protected-archive-${var.project_id}"
  location      = "US"
  force_destroy = true
  uniform_bucket_level_access = true

  encryption {
    default_kms_key_name = google_kms_crypto_key.crypto-key-for-bucket.id
  }

  versioning {
    enabled = true
  }

  depends_on = [google_kms_crypto_key_iam_binding.crypto_key_binding]

}

resource "google_pubsub_topic" "log-notification-topic" {
  name = "new-log-archive-notifications-${var.project_id}"
  kms_key_name = google_kms_crypto_key.crypto-key-for-bucket.id
}

resource "google_pubsub_subscription" "log_notification_sub" {
  name  = "log-archive-sub-${var.project_id}"
  topic = google_pubsub_topic.log-notification-topic.name
  
  ack_deadline_seconds = 20
}

resource "google_pubsub_topic_iam_binding" "binding" {
    topic   = google_pubsub_topic.log-notification-topic.id
    role    = "roles/pubsub.publisher"
    members = [
    "serviceAccount:${data.google_storage_project_service_account.gcs_account.email_address}"
  ]
}

resource "google_storage_notification" "notification" {
  bucket         = google_storage_bucket.logs_archive_cmek_bucket.name
  payload_format = "JSON_API_V1"
  topic          = google_pubsub_topic.log-notification-topic.id
  event_types    = ["OBJECT_FINALIZE",]
  custom_attributes = {
    priority = "high"
  }
  depends_on = [google_pubsub_topic_iam_binding.binding]
}

resource "google_logging_project_sink" "admin_activity_sink" {
    name = "admin-activity-logs-sink"
    destination = "storage.googleapis.com/${google_storage_bucket.logs_archive_cmek_bucket.name}"
    filter      = "log_id(\"cloudaudit.googleapis.com/activity\") OR log_id(\"cloudaudit.googleapis.com/system_event\")"

    unique_writer_identity = true
}

resource "google_storage_bucket_iam_binding" "log_router" {
  bucket = google_storage_bucket.logs_archive_cmek_bucket.name
  role = "roles/storage.objectCreator"
  members = [
    google_logging_project_sink.admin_activity_sink.writer_identity,
  ]
}