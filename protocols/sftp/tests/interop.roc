app [main!] {
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
	sftp: "../main.roc",
}

import pf.Cmd
import pf.Duration
import pf.Env
import pf.OsStr
import pf.Path
import pf.Random
import pf.Stdout
import Fixtures
import Operations

main! : List(OsStr) => Try({}, _)
main! = |args| {
	program = match args {
		[_, server] => server
		_ => {
			return Err(Usage("roc protocols/sftp/tests/interop.roc -- /path/to/sftp-server"))
		}
	}
	_ = Fixtures.verify({})?
	base = match Env.var!("TMPDIR") {
		Ok(value) => Path.from_os_str(value)
		Err(VarNotFound(_)) => "/tmp"
		Err(err) => {
			return Err(err)
		}
	}
	seed = Random.seed_u64!()?
	directory = Path.join(base, "roc-sftp-${seed.to_str()}")
	_ = Path.create_dir!(directory)?
	result = run!(program, directory)
	cleanup = Path.delete_all!(directory)
	_ = result?
	_ = cleanup?
	Stdout.line!("100 binary frames and 32 attribute fixtures passed. OpenSSH file operations and directory listing to EOF passed over local pipes.")
}

run! : OsStr, Path => Try({}, _)
run! = |program, directory| {
	child = Cmd.new(program)
		.args(["-d", Path.to_os_str(directory)])
		.stdin(Pipe)
		.stdout(Pipe)
		.stderr(Inherit)
		.timeout(Duration.seconds(30))
		.output_limit(MaxBytes(1_048_576))
		.spawn!()?
	result = Operations.run!(child)
	finished = match result {
		Ok(_) => match child.wait!() {
			Ok(output) => output.require_success().map_ok(|_| {})
			Err(err) => Err(err)
		}
		Err(_) => Ok({})
	}
	closed = child.close!()
	_ = result?
	_ = finished?
	closed
}
