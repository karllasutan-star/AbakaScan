"""Import the original phone result; do not run server inference again."""
import hashlib
import json
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from pydantic import (
    AwareDatetime, BaseModel, ConfigDict, Field, ValidationError, model_validator,
)
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from starlette.concurrency import run_in_threadpool

from app.core.auth import get_current_user
from app.database.database import get_db
from app.models.classification import ClassificationRecord
from app.models.mobile_sync import MobileSyncReceipt
from app.models.user import User
from app.services.image_service import (
    ImageValidationError, MAX_IMAGE_SIZE_BYTES, validate_image,
)

router = APIRouter(tags=["Mobile synchronization"])
Score = Annotated[float, Field(ge=0, le=1, allow_inf_nan=False)]


class MobileAnalysis(BaseModel):
    model_config = ConfigDict(extra="forbid")

    client_id: UUID
    predicted_grade: Literal["JK", "S-I", "S-S2"]
    confidence: Score
    grade_scores: dict[Literal["JK", "S-I", "S-S2"], Score]
    model_name: str = Field(min_length=1, max_length=125)
    created_at: AwareDatetime

    @model_validator(mode="after")
    def check_scores(self):
        if set(self.grade_scores) != {"JK", "S-I", "S-S2"}:
            raise ValueError("Include the three original grade scores.")
        if abs(sum(self.grade_scores.values()) - 1.0) > 0.02:
            raise ValueError("Grade scores must sum to approximately one.")
        if abs(self.grade_scores[self.predicted_grade] - self.confidence) > 0.0001:
            raise ValueError("Confidence must match the assigned grade score.")
        if self.confidence + 0.0001 < max(self.grade_scores.values()):
            raise ValueError("The assigned grade must have the highest score.")
        return self


def _receipt_response(receipt: MobileSyncReceipt, repeated: bool) -> dict:
    return {
        "client_id": receipt.client_id,
        "classification_id": receipt.classification_id,
        "already_synced": repeated,
        "deleted": receipt.classification_id is None,
        "source": "mobile_offline",
    }


def import_analysis(db: Session, user_id: int, analysis: MobileAnalysis, image_bytes: bytes) -> dict:
    canonical = json.dumps(
        analysis.model_dump(mode="json"), sort_keys=True, separators=(",", ":"),
    ).encode("utf-8")
    digest = hashlib.sha256(canonical + b"\x00" + image_bytes).hexdigest()
    key = (user_id, str(analysis.client_id))

    def existing_response(receipt):
        if receipt.payload_hash != digest:
            raise HTTPException(409, "This mobile record ID was already used for different data.")
        return _receipt_response(receipt, True)

    receipt = db.get(MobileSyncReceipt, key)
    if receipt is not None:
        return existing_response(receipt)

    extension = "png" if image_bytes.startswith(b"\x89PNG\r\n\x1a\n") else "jpg"
    try:
        validated = validate_image(
            image_bytes, f"mobile-{analysis.client_id}.{extension}", None,
        )
    except ImageValidationError as error:
        raise HTTPException(400, str(error)) from error

    record = ClassificationRecord(
        user_id=user_id,
        predicted_grade=analysis.predicted_grade,
        confidence=analysis.confidence,
        grade_scores=dict(analysis.grade_scores),
        model_name=f"Mobile offline: {analysis.model_name}",
        created_at=analysis.created_at,
        image_file_name=validated.file_name,
        image_mime_type=validated.mime_type,
        image_data=validated.image_bytes,
    )
    try:
        db.add(record)
        db.flush()
        receipt = MobileSyncReceipt(
            user_id=user_id,
            client_id=str(analysis.client_id),
            classification_id=record.classification_id,
            payload_hash=digest,
            source="mobile_offline",
        )
        db.add(receipt)
        db.commit()
        db.refresh(receipt)
    except IntegrityError:
        # If two retries race, the composite primary key lets one win. The
        # losing transaction also rolls back its tentative classification.
        db.rollback()
        receipt = db.get(MobileSyncReceipt, key)
        if receipt is None:
            raise
        return existing_response(receipt)
    except Exception:
        db.rollback()
        raise
    return _receipt_response(receipt, False)


@router.post("/classifications/mobile-sync")
async def sync_mobile_analysis(
    metadata: str = Form(..., max_length=8000),
    image: UploadFile = File(...),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    if current_user.role.upper() != "USER":
        raise HTTPException(403, "Only regular users can synchronize phone analyses.")
    try:
        analysis = MobileAnalysis.model_validate_json(metadata)
    except ValidationError as error:
        raise HTTPException(422, "Invalid mobile classification metadata.") from error

    # Bound memory use even if the sender lies about Content-Length.
    image_bytes = await image.read(MAX_IMAGE_SIZE_BYTES + 1)
    await image.close()
    if len(image_bytes) > MAX_IMAGE_SIZE_BYTES:
        raise HTTPException(413, "The image exceeds the 10 MB upload limit.")
    return await run_in_threadpool(
        import_analysis, db, current_user.user_id, analysis, image_bytes,
    )
