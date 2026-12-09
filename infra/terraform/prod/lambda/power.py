import json
import os
from datetime import datetime, timedelta, timezone

import boto3


ec2 = boto3.client("ec2")
instance_id = os.environ["INSTANCE_ID"]
holidays = json.loads(os.environ["HOLIDAYS"])
dhaka = timezone(timedelta(hours=int(os.environ["UTC_OFFSET_HOURS"])))


def handler(event, context):
    action = event["action"]
    today = datetime.now(dhaka).date().isoformat()
    print(f"action={action} instance={instance_id} dhaka_date={today}")

    if action == "start" and today in holidays:
        result = "skipped-holiday"
    elif action == "start":
        response = ec2.start_instances(InstanceIds=[instance_id])
        result = response["StartingInstances"][0]["CurrentState"]["Name"]
    elif action == "stop":
        response = ec2.stop_instances(InstanceIds=[instance_id])
        result = response["StoppingInstances"][0]["CurrentState"]["Name"]
    else:
        raise ValueError("Expected action start or stop")

    print(f"action={action} result={result}")
    return {"action": action, "result": result}
