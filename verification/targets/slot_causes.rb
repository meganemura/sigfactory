# frozen_string_literal: true

# The words for what keeps a type slot untyped (slots.rb), and which of
# them a public count may hold. It loads no gem: the job that publishes
# the counts has none installed.
module SlotCauses
  # A rule that refuses a slot on its own, by the reason's text. The name is
  # what the public page prints.
  RULES = [
    [/checker read no def of it/, "def the checker does not read (define_method, unread file)"],
    [/instance_variable_set at /, "instance_variable_set on an object the checker does not follow"],
    [/its `super` at \S+ may run a body the checker does not read/, "`super` whose method the checker does not read"],
    [/a statement above the def at \S+ may call it before Ruby reads the def/, "method its class body calls before the def"],
    [/a local it reads is written again/, "local written again in a block, loop, or rescue"],
    [/a local it reads holds a value the checker typed while a part of it is untyped/, "local holding a partly untyped value"],
    [/attribute reader of @\w+, for which sigfactory decides no type/, "attribute reader with no decided variable type"],
    [/the helper \S+ writes it on the view/, "instance variable a helper writes on the view"],
    [/renders a template the text does not name/, "render of a template the text does not name"],
    [/renders \S+ outside an action/, "render outside an action"],
    [/a render sigfactory cannot read may run/, "render sigfactory cannot read"],
    [/could not resolve the call at/, "unresolved call that may reach the method"],
    [/does not keep the keys of this hash/, "hash whose keys the checker drops"],
    [/a module writes it/, "instance variable a module writes"],
    [/written outside an instance method/, "instance variable written outside an instance method"],
    [/mutable array is untyped/, "mutable array the checker widens"],
[/may replace it/, "method a dynamic definition may replace"],
[/names it, and something may call it by that name/, "method a symbol names, which something may call"],
[/can end before it writes @\w+/, "action that can end before it writes the variable"],
[/runs the action \S+ too/, "view that several actions run"],
[/renders \S+ from its code/, "partial rendered from controller code"],
[/inherits from \S+, whose code may build it/, "class a library may build"],
[/a call of send at .* names its method at run time/, "send of a computed name"],
[/may write any instance variable by a name/, "instance variable written by a computed name"],
[/a template writes it too/, "instance variable a template writes too"],
[/may answer in its place and stays untyped/, "override that has no type"],
[/its `super` at .* runs the method of the class/, "super of a module over a library method"],
[/attribute writer on \S+ can store other values/, "attribute writer that may store other values"],
  ].freeze

  # A reason that names what the slot lost its type to.
  LINKS = [
    /\A(\S+) leaves (@\w+) untyped/,
    /which stays untyped: .*first unknown: `([^`]+)`/,
    /it calls \S+ on (@\w+), which stays untyped/,
    /attribute reader of (@\w+), which stays untyped/,
    /because the result of `([^`]+)`/,
    /because the receiver `([^`]+)`/,
    /first unknown: `([^`]+)`/,
  ].freeze

  # A reason that says the value is untyped and names nothing to follow.
  UNNAMED = [
    [/value passed at \S+ is untyped/, "argument the checker typed untyped at a call"],
    [/value written at \S+ is untyped/, "value written that the checker typed untyped"],
    [/is untyped \(the def at/, "body value the checker typed untyped"],
  ].freeze

  UNWRITTEN = "instance variable read before any write the checker follows"
  LOST = "value lost after a call to a typed method"
  CYCLE = "cycle between untyped slots"
  LIBRARY = "library method with no type"
  OTHER = "other"

  # The causes a public count is grouped by. A cause of report["causes"]
  # can hold a name of the app after LIBRARY or OTHER, so `published` puts
  # such causes together under the plain word.
  PUBLIC = [*RULES.map(&:last), *UNNAMED.map(&:last), UNWRITTEN, LOST, CYCLE, LIBRARY, OTHER].freeze

  def self.published(cause) = [LIBRARY, OTHER].find { cause.start_with?("#{_1}: ") } || cause
end
