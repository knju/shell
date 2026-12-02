pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import qs.services

Scope {
    IpcHandler {
        function toggle(): void {
            const state = ShellState.forActive();
            if (state)
                state.controlcenter = !state.controlcenter;
        }

        function open(): void {
            const state = ShellState.forActive();
            if (state)
                state.controlcenter = true;
        }

        function close(): void {
            const state = ShellState.forActive();
            if (state)
                state.controlcenter = false;
        }

        function refresh(): void {
            const state = ShellState.forActive();
            if (state)
                state.controlcenterRefreshNonce++;
        }

        target: "controlcenter"
    }

    Variants {
        model: Screens.screens

        Scope {
            id: scope

            required property ShellScreen modelData

            ControlDrawer {
                screen: scope.modelData
                screenState: ShellState.forScreen(scope.modelData)
            }
        }
    }
}
