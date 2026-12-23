output "vpc_id" {
  description = "ID созданной VPC"
  value       = aws_vpc.main.id
}

output "web_sg_id" {
  description = "ID группы безопасности веб-серверов"
  value       = aws_security_group.web_sg.id
}
