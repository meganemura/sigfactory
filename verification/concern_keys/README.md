# A route's key in a concern, and two smaller rules

The rules ran on 6c8ba7a80 with scarp.

`shop_cases.rb` asks who gets the method of a concern that reads `params[:key]`.
The rule writes `::String` where every route of every controller that holds the concern gives the key.
Each form has a controller, a concern, a route, and a key of its own, and `ONLY` names the words of the forms that stand in the shop.
Boot one form beside the control (`ONLY=kqa,kqo`), because most forms take the type from the control too.

The type was `::String` and Rails gave nil for these:

| Word | Form |
| --- | --- |
| kqo, kqp | a page of another controller extends itself with the concern, in ERB and in builder |
| kqv | the anonymous controller of an RSpec controller spec includes it |
| kqw | a test of a view includes it, and its `params` are the test controller's |

The cause is one question that two places answer apart.
The text is asked whether something but a class takes the module, and an `include` without a receiver counts as a class.
The booted app is asked which classes hold it, and it knows no class of a test and no block that a call runs on a new class.
An `include` settles nothing unless the booted app holds the class it stands in, and a template can extend its page.

The other 19 forms had no type.

`module_variable_cases.rb` holds 30 forms of a variable that a module and the classes around it write: 13 had a right union, 17 no type.
`current_shop_cases.rb` holds 8 readers of `CurrentAttributes`: none was wrong.

## The concern given by another module

`carried_shop_cases.rb` gives the concern to a view test, a page, a helper, and a spec's controller by a module that includes it, so that text never names the concern. All four are untyped: a concern that another module includes keeps no type for its key.
