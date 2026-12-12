import pf.Env
import Settings

ServerAuth :: [].{
	Config : [Shared(Str), Accounts(Dict(Str, Str))]
	Identity : [Transient, Account(Str)]
	read! : {} => Try(Config, _)
	read! = |_| match Env.var!("IRC_ACCOUNTS") {
		Ok(value) => parse(value.to_str_try() ? |_| InvalidAccounts).map_ok(|fields| Accounts(fields))
		Err(VarNotFound(_)) => Settings.password!({}).map_ok(|token| Shared(token))
		Err(err) => Err(err)
	}
	parse : Str -> Try(Dict(Str, Str), [InvalidAccounts])
	parse = |text| {
		lines = text.drop_suffix("\n").split_on("\n")
		_ = (if (lines.len() <= 12) Ok({}) else Err(InvalidAccounts))?
		lines.fold(
			Ok(Dict.empty()),
			|result, line| {
				fields = result?
				{ before: name, after: token } = line.split_first("=") ? |_| InvalidAccounts
				valid_name = name != "" and name.count_utf8_bytes() <= 32 and Str.to_utf8(name).all(|byte| (byte >= 'a' and byte <= 'z') or (byte >= '0' and byte <= '9') or byte == '_' or byte == '-')
				valid_token = Settings.matches(token, token) and !Str.to_utf8(token).any(|byte| [0, 10, 13].contains(byte)) and name.count_utf8_bytes() + 1 + token.count_utf8_bytes() <= 128
				_ = (if (valid_name and valid_token and !fields.contains(name) and !fields.to_list().any(|(_, value)| Settings.matches(value, token))) Ok({}) else Err(InvalidAccounts))?
				Ok(fields.insert(name, token))
			},
		)
	}
	verify : Config, Str, List(Identity) -> Try(Identity, [Denied])
	verify = |config, credential, occupied| match config {
		Shared(expected) => if (Settings.matches(credential, expected)) Ok(Transient) else Err(Denied)
		Accounts(fields) => {
			{ before: name, after: token } = credential.split_first(":") ? |_| Denied
			expected = fields.get(name) ? |_| Denied
			if (Settings.matches(token, expected) and !occupied.contains(Account(name))) Ok(Account(name)) else Err(Denied)
		}
	}
}

accounts = Dict.from_list([("alice", "alice-test-token"), ("bob", "bob-private-token")])

expect ServerAuth.parse("alice=alice-test-token\nbob=bob-private-token\n") == Ok(accounts)
expect ["", "alice=short", "Alice=alice-test-token", "a b=alice-test-token", "a=alice-test-token\na=bob-private-token", "a=alice-test-token\nb=alice-test-token", "a=alice-test-token\n\n", "a=alice-test-token\r", "a=alice-test-toke\u(0000)"].all(|text| ServerAuth.parse(text) == Err(InvalidAccounts))
expect ServerAuth.parse(Str.join_with(List.repeat("a=alice-test-token", 13), "\n")) == Err(InvalidAccounts)
expect ServerAuth.parse("a=${Str.repeat("x", 127)}") == Err(InvalidAccounts)
expect ServerAuth.verify(Accounts(accounts), "alice:alice-test-token", []) == Ok(Account("alice"))
expect ServerAuth.verify(Accounts(accounts), "alice:alice-test-token", [Account("alice")]) == Err(Denied)
expect ["local-test-token", "alice:bob-private-token", "bob:alice-test-token", "unknown:alice-test-token"].all(|credential| ServerAuth.verify(Accounts(accounts), credential, []) == Err(Denied))
expect ServerAuth.verify(Shared("local-test-token"), "local-test-token", [Transient]) == Ok(Transient)
expect ServerAuth.parse("a=private-token:with=value").map_ok(|fields| ServerAuth.verify(Accounts(fields), "a:private-token:with=value", [])) == Ok(Ok(Account("a")))
