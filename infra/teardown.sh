#!/usr/bin/env bash
# Terminate the lab instance and delete its security group (stops all charges).
set -euo pipefail
cd "$(dirname "$0")/.."; source .secrets/ids
aws ec2 terminate-instances --instance-ids "$IID" >/dev/null
aws ec2 wait instance-terminated --instance-ids "$IID"
aws ec2 delete-security-group --group-id "$SG"
echo "Terminated $IID and deleted $SG"
