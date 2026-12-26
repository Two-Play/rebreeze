Parts of the lock screen that use modules of Plasma which are not a public,
stable interface. Each is loaded with a `Loader` from `LockUi.qml`: if one
no longer loads after a Plasma update, only that part is missing (no caps
lock hint, no media controls, …) and unlocking with the password still
works. Nothing in here may be needed for unlocking.
