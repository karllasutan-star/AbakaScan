"""Receipts for idempotent, account-owned imports from the Android workspace."""
from datetime import datetime

from sqlalchemy import DateTime, ForeignKey, Integer, String, func
from sqlalchemy.orm import Mapped, mapped_column

from app.database.database import Base


class MobileSyncReceipt(Base):
    __tablename__ = "mobile_sync_receipts"

    user_id: Mapped[int] = mapped_column(
        ForeignKey("users.user_id", ondelete="CASCADE"), primary_key=True,
    )
    client_id: Mapped[str] = mapped_column(String(36), primary_key=True)
    # Keep the receipt if the server copy is subsequently deleted. A lost
    # acknowledgement must not cause a retry to resurrect a deleted record.
    classification_id: Mapped[int | None] = mapped_column(
        ForeignKey("classification_records.classification_id", ondelete="SET NULL"),
        nullable=True,
        unique=True,
    )
    payload_hash: Mapped[str] = mapped_column(String(64), nullable=False)
    source: Mapped[str] = mapped_column(String(30), default="mobile_offline")
    received_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=False,
    )
