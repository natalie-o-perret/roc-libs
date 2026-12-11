import Client
import Server

BouncerState :: [].{
	State : { upstream : Client.State, downstream : [Detached, Attached(Server.State)], server : Str, channels : Dict(Str, Str), history : List(Str), limit : U64 }
	Err : [InvalidConfig, InvalidLine, LineTooLong, NotReady, Closed, InvalidPhase, AlreadyAttached, NoDownstream]
	Output : { state : State, upstream : List(Str), downstream : List(Str), auth : [NoAuth, Verify(Str)], close : Bool }
	output : State -> Output
	output = |state| { state, upstream: [], downstream: [], auth: NoAuth, close: False }
}
