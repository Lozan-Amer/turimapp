# AI-assisted (Claude), TUR-14. Needs human review.
from concurrent.futures import ThreadPoolExecutor

import pytest

URL = "/me/working-hours"
SUNDAY = {"weekday": 7, "opens": "09:00", "closes": "17:00"}
FRIDAY = {"weekday": 5, "opens": "08:30", "closes": "13:15"}


@pytest.fixture
def sign_up(client, as_user):
    """Create a profile and return the headers of its user."""

    def create(user_id="dana", role="owner"):
        headers = as_user(user_id)
        client.post("/me", json={"name": user_id, "role": role}, headers=headers)
        return headers

    return create


def test_new_owner_has_no_working_hours(client, sign_up):
    response = client.get(URL, headers=sign_up())
    assert (response.status_code, response.json()) == (200, [])


def test_owner_saves_the_week_and_sees_it_in_order(client, sign_up):
    dana = sign_up()

    saved = client.put(URL, json=[SUNDAY, FRIDAY], headers=dana)

    assert (saved.status_code, saved.json()) == (200, [FRIDAY, SUNDAY])
    assert client.get(URL, headers=dana).json() == [FRIDAY, SUNDAY]


def test_a_day_can_have_a_break(client, sign_up):
    dana = sign_up()
    morning = {"weekday": 1, "opens": "09:00", "closes": "13:00"}
    evening = {"weekday": 1, "opens": "16:00", "closes": "19:00"}

    assert client.put(URL, json=[evening, morning], headers=dana).status_code == 200

    assert client.get(URL, headers=dana).json() == [morning, evening]


def test_saving_again_replaces_the_old_week(client, sign_up):
    dana = sign_up()
    client.put(URL, json=[SUNDAY, FRIDAY], headers=dana)

    longer_sunday = SUNDAY | {"closes": "20:00"}
    client.put(URL, json=[longer_sunday], headers=dana)
    assert client.get(URL, headers=dana).json() == [longer_sunday]

    client.put(URL, json=[], headers=dana)
    assert client.get(URL, headers=dana).json() == []


def test_owners_do_not_see_or_change_each_other(client, sign_up):
    dana, saeed = sign_up("dana"), sign_up("saeed")
    client.put(URL, json=[SUNDAY], headers=dana)
    client.put(URL, json=[FRIDAY], headers=saeed)

    assert client.get(URL, headers=dana).json() == [SUNDAY]
    assert client.get(URL, headers=saeed).json() == [FRIDAY]


def test_only_a_signed_in_owner_may_use_it(client, sign_up):
    assert client.get(URL).status_code == 401
    assert client.put(URL, json=[]).status_code == 401

    noa = sign_up("noa", role="customer")
    assert client.get(URL, headers=noa).status_code == 403
    assert client.put(URL, json=[], headers=noa).status_code == 403


@pytest.mark.parametrize(
    "week",
    [
        [SUNDAY | {"closes": "08:00"}],
        [SUNDAY | {"closes": "09:00"}],
        [SUNDAY, SUNDAY | {"opens": "16:45", "closes": "19:00"}],
        [SUNDAY, SUNDAY],
        [SUNDAY | {"weekday": 0}],
        [SUNDAY | {"weekday": 8}],
        [SUNDAY | {"opens": "09:10"}],
        [SUNDAY | {"opens": "09:00:30"}],
        [SUNDAY | {"opens": "09:00Z"}],
        [SUNDAY | {"opens": "25:00"}],
        [{"weekday": 7, "opens": "09:00"}],
    ],
    ids=[
        "closes before it opens",
        "empty range",
        "overlap",
        "same range twice",
        "day 0",
        "day 8",
        "not a quarter of an hour",
        "seconds",
        "time zone",
        "no such hour",
        "no closing time",
    ],
)
def test_wrong_hours_get_422_and_keep_the_old_week(client, sign_up, week):
    dana = sign_up()
    client.put(URL, json=[FRIDAY], headers=dana)

    assert client.put(URL, json=week, headers=dana).status_code == 422
    assert client.get(URL, headers=dana).json() == [FRIDAY]


def test_two_saves_at_the_same_moment_do_not_mix(client, sign_up):
    dana = sign_up()
    weeks = [[SUNDAY | {"opens": f"{hour:02}:00"}] for hour in range(6, 14)]

    with ThreadPoolExecutor() as threads:
        saves = list(threads.map(lambda week: client.put(URL, json=week, headers=dana), weeks))

    assert {save.status_code for save in saves} == {200}
    assert client.get(URL, headers=dana).json() in weeks
