"""Wipe Drunkva back to nothing.

    python reset.py            # delete every row and every uploaded photo
    python reset.py --demo     # wipe, then load the demo cast and history

After a bare wipe there are no accounts at all. Open the app and it will offer to
create one; that account gets a fresh token and owns everything you log from then on.
"""

import shutil
import sys

import db
import media
from config import DB_PATH


def wipe(load_demo: bool = False) -> None:
    db.wipe_everything()

    if media.MEDIA_DIR.exists():
        shutil.rmtree(media.MEDIA_DIR)
    media.ensure_dir()

    if load_demo:
        import seed

        seed.seed(force=True)
        users = db.list_users()
        print(f"Demo data loaded: {len(users)} athletes.")
        return

    print(f"Wiped {DB_PATH}. No accounts, no sessions, no photos.")
    print("Create your account from the app's sign-up screen.")


if __name__ == "__main__":
    wipe(load_demo="--demo" in sys.argv)
