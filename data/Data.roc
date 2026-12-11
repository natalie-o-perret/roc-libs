## Deterministic traversal and transformation of decoded data trees.
import DataValue
import DataWalk
import DataTransform

Data :: [].{
	Value : DataValue
	Path : DataValue.Path

	## Root first, then sorted object keys and array indexes. Root path is `[]`.
	## Return new state from each visit, or stop with an unchanged error.
	walk : Value, state, (Path, Value, state -> Try(state, err)) -> Try(state, err)
	walk = |value, state, visit| DataWalk.run(value, [], state, visit)

	## Children first, then their container. Callback errors pass through.
	transform : Value, (Path, Value -> Try(Value, err)) -> Try(Value, err)
	transform = |value, change| DataTransform.run(value, [], change)
}

expect Data.walk(Array([Null]), 0, |_, _, count| Ok(count + 1)) == Ok(2)
expect Data.transform(Number("1"), |_, _| Ok(String("one"))) == Ok(String("one"))
