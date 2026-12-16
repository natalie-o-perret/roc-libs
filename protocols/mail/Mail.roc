## Pure mail wire formats. Connections, TLS, authentication and storage stay outside.
import Smtp
import Pop3
import Message
import FramingTests

Mail :: [].{
	Smtp : Smtp
	Pop3 : Pop3
	Message : Message
}

expect Mail.Smtp.command(Data) == Ok("DATA\r\n")
expect Mail.Pop3.command(Capa) == Ok("CAPA\r\n")
expect Mail.Message.text([], "hello").map_ok(Mail.Message.read).is_ok()
