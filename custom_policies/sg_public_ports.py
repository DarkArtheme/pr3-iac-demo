# Правило 3: из интернета (0.0.0.0/0, ::/0) можно открывать только порты 80 и 443
from checkov.common.bridgecrew.severities import BcSeverities, Severities
from checkov.common.models.enums import CheckCategories, CheckResult
from checkov.terraform.checks.resource.base_resource_check import BaseResourceCheck

PUBLIC_CIDRS = {"0.0.0.0/0", "::/0"}
ALLOWED_PUBLIC_PORTS = {80, 443}


class SecurityGroupPublicPorts(BaseResourceCheck):
    def __init__(self) -> None:
        super().__init__(
            name="Из интернета разрешены только порты 80 и 443",
            id="CKV_CUSTOM_3",
            categories=(CheckCategories.NETWORKING,),
            supported_resources=("aws_security_group",),
        )
        self.severity = Severities[BcSeverities.HIGH]

    def scan_resource_conf(self, conf):
        for rule in conf.get("ingress", []):
            cidrs = set(rule.get("cidr_blocks", [[]])[0] or []) | set(rule.get("ipv6_cidr_blocks", [[]])[0] or [])
            if not cidrs & PUBLIC_CIDRS:
                continue
            from_port = int(rule.get("from_port", [0])[0])
            to_port = int(rule.get("to_port", [0])[0])
            # Диапазон портов должен целиком состоять из разрешённых (80-80, 443-443)
            if from_port != to_port or from_port not in ALLOWED_PUBLIC_PORTS:
                return CheckResult.FAILED
        return CheckResult.PASSED


check = SecurityGroupPublicPorts()
