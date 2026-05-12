from pydantic import BaseModel, Field
from enum import Enum


class NotificationType(str, Enum):
    badge_unlocked = "badge_unlocked"
    message = "message"
    alert = "alert"
    reward = "reward"


class SendNotificationRequest(BaseModel):
    userId: str
    title: str
    body: str
    type: NotificationType = NotificationType.alert
    data: dict[str, str] = Field(default_factory=dict)

    class Config:
        json_schema_extra = {
            "example": {
                "userId": "uid_abc123",
                "title": "You earned a badge!",
                "body": "Congrats on completing your first challenge.",
                "type": "badge_unlocked",
                "data": {"screen": "badges"},
            }
        }


class BulkNotificationRequest(BaseModel):
    userIds: list[str]
    title: str
    body: str
    type: NotificationType = NotificationType.alert
    data: dict[str, str] = Field(default_factory=dict)

    class Config:
        json_schema_extra = {
            "example": {
                "userIds": ["uid_1", "uid_2"],
                "title": "New reward available!",
                "body": "Check your inbox for a surprise gift.",
                "type": "reward",
                "data": {},
            }
        }


class TopicNotificationRequest(BaseModel):
    topic: str
    title: str
    body: str
    type: NotificationType = NotificationType.alert

    class Config:
        json_schema_extra = {
            "example": {
                "topic": "all_users",
                "title": "App update available",
                "body": "We've added new features. Update now!",
                "type": "alert",
            }
        }
