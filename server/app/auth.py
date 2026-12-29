# AI-assisted (Claude), TUR-13. Needs human review.
"""Who is calling (401 if unknown) and what they may do (403 if not allowed)."""

from collections.abc import Callable
from functools import lru_cache
from typing import Annotated, Any

import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.config import firebase_project_id
from app.database import Role, User, get_session

# Google's public keys. They can only check a signature, so this server holds no Firebase secret.
GOOGLE_KEYS_URL = (
    "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com"
)

_bearer = HTTPBearer(auto_error=False, description="Firebase ID token")


@lru_cache
def get_google_keys() -> jwt.PyJWKClient:
    return jwt.PyJWKClient(GOOGLE_KEYS_URL)


def _unauthorized() -> HTTPException:
    return HTTPException(
        status.HTTP_401_UNAUTHORIZED,
        "Sign in is required",
        headers={"WWW-Authenticate": "Bearer"},
    )


def get_claims(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer)],
    google_keys: Annotated[jwt.PyJWKClient, Depends(get_google_keys)],
) -> dict[str, Any]:
    """Check the Firebase ID token and return what it says about the user.

    The checks are the ones Firebase lists for servers that verify tokens themselves:
    https://firebase.google.com/docs/auth/admin/verify-id-tokens
    """
    if credentials is None:
        raise _unauthorized()
    token = credentials.credentials
    project_id = firebase_project_id()
    try:
        claims = jwt.decode(
            token,
            google_keys.get_signing_key_from_jwt(token),
            algorithms=["RS256"],
            audience=project_id,
            issuer=f"https://securetoken.google.com/{project_id}",
            leeway=10,  # seconds, for computers whose clocks differ a little
            options={"require": ["exp", "iat", "aud", "iss", "sub"]},
        )
    except jwt.PyJWKClientConnectionError as error:
        raise HTTPException(
            status.HTTP_503_SERVICE_UNAVAILABLE, "Cannot check the sign-in right now"
        ) from error
    except jwt.PyJWTError as error:
        raise _unauthorized() from error
    if not claims["sub"]:
        raise _unauthorized()
    return claims


Claims = Annotated[dict[str, Any], Depends(get_claims)]


def get_user_id(claims: Claims) -> str:
    return claims["sub"]


def get_user_email(claims: Claims) -> str | None:
    return claims.get("email")


UserId = Annotated[str, Depends(get_user_id)]
UserEmail = Annotated[str | None, Depends(get_user_email)]
DbSession = Annotated[Session, Depends(get_session)]


def require_role(role: Role) -> Callable[..., User]:
    """Protect an endpoint so that only one kind of account can use it.

    Example: `owner: Annotated[User, Depends(require_role(Role.OWNER))]`
    """

    def check(user_id: UserId, session: DbSession) -> User:
        user = session.get(User, user_id)
        if user is None or user.role != role:
            raise HTTPException(status.HTTP_403_FORBIDDEN, "Not allowed for this account")
        return user

    return check
