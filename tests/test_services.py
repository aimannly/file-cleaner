from __future__ import annotations

from filecleaner import services
from filecleaner.services import ServiceState, resume


class FakeAdvapi:
    """Minimal advapi32 surface used by WindowsServiceController."""

    def __init__(self) -> None:
        self.accesses: list[int] = []
        self.closed: list[int] = []
        self.controlled: list[int] = []
        self.started: list[int] = []

    def OpenSCManagerW(self, machine, database, access: int) -> int:
        return 100

    def OpenServiceW(self, manager, name: str, access: int) -> int:
        self.accesses.append(access)
        return 200

    def CloseServiceHandle(self, handle: int) -> int:
        self.closed.append(handle)
        return 1

    def ControlService(self, handle: int, control: int, status) -> int:
        self.controlled.append(control)
        return 1

    def StartServiceW(self, handle: int, num_args: int, args) -> int:
        self.started.append(handle)
        return 1


def _controller(api: FakeAdvapi) -> services.WindowsServiceController:
    controller = object.__new__(services.WindowsServiceController)
    controller._api = api
    return controller


def test_is_running_requests_only_query_status() -> None:
    api = FakeAdvapi()
    controller = _controller(api)
    controller._status = lambda handle: services._SERVICE_RUNNING

    assert controller.is_running("svc") is True

    assert api.accesses == [services._SERVICE_QUERY_STATUS]
    assert api.closed == [100, 200]


def test_stop_requests_query_and_stop_rights_only() -> None:
    api = FakeAdvapi()
    controller = _controller(api)
    states = iter((services._SERVICE_RUNNING, services._SERVICE_STOPPED))
    controller._status = lambda handle: next(states)

    controller.stop("svc")

    assert api.accesses == [
        services._SERVICE_QUERY_STATUS | services._SERVICE_STOP
    ]
    assert api.controlled == [services._SERVICE_CONTROL_STOP]


def test_start_requests_query_and_start_rights_only() -> None:
    api = FakeAdvapi()
    controller = _controller(api)
    controller._status = lambda handle: services._SERVICE_STOPPED

    controller.start("svc")

    assert api.accesses == [
        services._SERVICE_QUERY_STATUS | services._SERVICE_START
    ]
    assert api.started == [200]


def test_resume_restarts_services_in_reverse_stop_order() -> None:
    class RecordingController:
        def __init__(self) -> None:
            self.started: list[str] = []

        def start(self, name: str) -> None:
            self.started.append(name)

    controller = RecordingController()
    states = (
        ServiceState("first", True, True, True),
        ServiceState("second", True, True, True),
        ServiceState("never-stopped", True, True, False),
    )

    warnings = resume(states, controller)

    assert warnings == ()
    assert controller.started == ["second", "first"]
