output "bucket_name" {
    value = google_storage_bucket.logs_archive_cmek_bucket.name
}

output "pubsub_topic_name" {
    value = google_pubsub_topic.log-notification-topic.name
}

output "sink_name" {
    value = google_logging_project_sink.admin_activity_sink.name
}

output "kms_key_id" {
    value = google_kms_crypto_key.crypto-key-for-bucket.id
}
