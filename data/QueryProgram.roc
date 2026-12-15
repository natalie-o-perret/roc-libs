import DataValue

QueryProgram := [Identity, Field(Str), Index(I64), Each, Literal(DataValue), Pipe(List(QueryProgram)), Map(QueryProgram), Collect(QueryProgram), Project(List((Str, QueryProgram))), Select(QueryProgram), Builtin(Str)]
