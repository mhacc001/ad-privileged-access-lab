#!/usr/bin/env bash
# Launch the lab domain controller on AWS: Windows Server 2022, t3.medium, 40 GB gp3.
# WinRM (5985) and RDP (3389) are open to YOUR IP only. Admin password is generated locally into .secrets/ and never printed.
set -euo pipefail
cd "$(dirname "$0")/.."; mkdir -p .secrets
MYIP=$(curl -s https://checkip.amazonaws.com)/32
[ -f .secrets/admin_pw ] || python3 -c "import secrets,string;a=string.ascii_letters+string.digits;print('Lab-'+''.join(secrets.choice(a) for _ in range(18))+'!9')" > .secrets/admin_pw
sed "s|__PW__|$(cat .secrets/admin_pw)|" infra/userdata.ps1.tmpl > .secrets/userdata.ps1
AMI=$(aws ec2 describe-images --owners amazon --filters "Name=name,Values=Windows_Server-2022-English-Full-Base-*" \
      --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
SG=$(aws ec2 create-security-group --group-name ad-lab-sg --description "AD lab: WinRM/RDP from my IP" --query GroupId --output text)
aws ec2 authorize-security-group-ingress --group-id "$SG" --protocol tcp --port 5985 --cidr "$MYIP"
aws ec2 authorize-security-group-ingress --group-id "$SG" --protocol tcp --port 3389 --cidr "$MYIP"
IID=$(aws ec2 run-instances --image-id "$AMI" --instance-type t3.medium --security-group-ids "$SG" \
      --block-device-mappings 'DeviceName=/dev/sda1,Ebs={VolumeSize=40,VolumeType=gp3}' \
      --user-data file://.secrets/userdata.ps1 \
      --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=ad-lab-dc01}]' --query 'Instances[0].InstanceId' --output text)
aws ec2 wait instance-running --instance-ids "$IID"
aws ec2 describe-instances --instance-ids "$IID" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text > .secrets/host
printf 'SG=%s\nIID=%s\n' "$SG" "$IID" > .secrets/ids
echo "Launched $IID. Wait ~10 min for userdata + reboot, then: python3 infra/run.py scripts/00-promote-dc.ps1 -- -DsrmPassword <pw>"
