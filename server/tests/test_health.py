# AI-assisted (Claude), TUR-10. Needs human review.
from app.health import get_health


def test_health_is_ok():
    assert get_health() == {"status": "ok"}
