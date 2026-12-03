variable "request_id" {
  type        = string
  description = "Four-digit request ID, e.g. 0001"
}

variable "class" {
  type        = string
  description = "Worker class from classes.yml: xs, s, m or l"
}

variable "node_count" {
  type = number
}
