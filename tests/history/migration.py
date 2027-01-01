import fcntl
from pathlib import Path
import sqlite3
import subprocess
import tempfile
import unittest


class Migration(unittest.TestCase):
    def test_rollback_and_writer_exclusion(self):
        tool = Path(__file__).resolve().parents[2] / "tools/history"
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root)
            db = directory / "v1.sqlite"
            stage = directory / "candidate.sqlite"
            target = directory / "history-v2.sqlite"

            def call(*args, succeeds=True):
                result = subprocess.run([tool, *args], capture_output=True)
                self.assertEqual(result.returncode == 0, succeeds, result.stderr)

            connection = sqlite3.connect(db)
            connection.executescript("""
                pragma user_version = 1;
                create table history_buckets(range,kind,unit,resolution,start_date,min,
                      avg,max,last,last_sample_date,count,updated_at);
                insert into history_buckets values('1h','cpu.total','percent',1,0,0,0,0,0,500000,1,0);
                insert into history_buckets values('1h','cpu.total','percent',1,3000000,21,34,47,47,3700000,2,0);
                insert into history_buckets values('6h','cpu.total','percent',10,0,0,25,47,47,3700000,3,0);
                insert into history_buckets values('24h','cpu.total','percent',60,0,0,25,47,47,3700000,3,0);
            """)
            call("stage", db, stage)
            call("stage", db, stage, succeeds=False)
            call("install", stage, "--directory", root)
            original = target.read_bytes()
            with (directory / "history.lock").open("a") as f:
                fcntl.flock(f, fcntl.LOCK_EX)
                call("install", stage, "--directory", root, succeeds=False)
            connection.execute("delete from history_buckets where range='1h'")
            connection.commit()
            call("install", db, "--directory", root)
            backup = next(directory.glob("before-*.sqlite"))
            call("restore", backup, "--directory", root)
            self.assertEqual(original, target.read_bytes())
            for sql in ("start_date=1", "last_sample_date=60000000", "avg=1000", "count=0"):
                connection.execute("begin")
                connection.execute("update history_buckets set " + sql)
                connection.commit()
                call("verify", db, succeeds=False)
                connection.execute("update history_buckets set start_date=0,last_sample_date=3700000,avg=25,count=3")
                connection.commit()
            connection.close()


if __name__ == "__main__":
    unittest.main()
