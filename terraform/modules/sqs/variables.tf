variable "main_queue_name" {
  description = "Name of the main invoice processing queue"
  type        = string
}

variable "dlq_name" {
  description = "Name of the dead letter queue"
  type        = string
}

variable "visibility_timeout_seconds" {
  description = "Visibility timeout of the main queue"
  type        = number
  default     = 180
}

variable "dlq_visibility_timeout_seconds" {
  description = "Visibility timeout of the dead letter queue"
  type        = number
  default     = 60
}

variable "message_retention_seconds" {
  description = "Message retention period of the main queue"
  type        = number
  default     = 345600
}

variable "dlq_message_retention_seconds" {
  description = "Message retention period of the dead letter queue"
  type        = number
  default     = 1209600
}

variable "receive_wait_time_seconds" {
  description = "Long polling wait time"
  type        = number
  default     = 20
}

variable "max_receive_count" {
  description = "Maximum receives before moving a message to the DLQ"
  type        = number
  default     = 3
}