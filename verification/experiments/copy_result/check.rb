# frozen_string_literal: true

require "prism"

# This interpreter is only for the fixed setup and observation in run_case.
# State is the result class of unpack1("m") and whether the String is frozen.
State = Data.define(:result, :frozen)

def transfer(node, original)
  case node
  when Prism::LocalVariableReadNode
    original if node.name == :s
  when Prism::StringNode
    State.new(String, true) if node.unescaped == "YQ=="
  when Prism::ParenthesesNode
    body = node.body
    transfer(body.body.first, original) if body.is_a?(Prism::StatementsNode) && body.body.one?
  when Prism::CallNode
    return if node.block || node.safe_navigation?
    receiver = node.receiver
    if node.name == :fetch && receiver.is_a?(Prism::ArrayNode) && receiver.elements.one?
      args = node.arguments&.arguments
      return unless args&.one? && args.first.is_a?(Prism::IntegerNode) && args.first.value.zero?

      return transfer(receiver.elements.first, original)
    end
    return if node.arguments
    state = transfer(receiver, original)
    return unless state

    case node.name
    when :freeze then state.with(frozen: true)
    when :clone then state
    when :dup then State.new(String, false)
    when :+@ then state.frozen ? State.new(String, false) : state
    end
  end
end

def predict(expression, body)
  # Parse with s bound as a local, never as a bare method call.
  tree = Prism.parse("s = nil\n#{expression}")
  return unless tree.success? && tree.value.statements.body.size == 2
  result = case body
           when Prism::IntegerNode then Integer
           when Prism::StringNode then String
           else return
           end
  transfer(tree.value.statements.body.last, State.new(result, false))
end

def run_case(expression, literal)
  body = Prism.parse(literal).value.statements.body.fetch(0)
  expected = predict(expression, body)
  raise "unclassified: #{expression}" unless expected
  # Only the constants generated below enter this fresh binding.
  source = <<~SRC
    # frozen_string_literal: true
    s = +"YQ=="
    def s.unpack1(format, offset: 0) = #{literal}
    t = #{expression}
    [t.unpack1("m"), t.frozen?]
  SRC
  value, frozen = eval(source, binding, __FILE__, __LINE__) # rubocop:disable Security/Eval
  raise [source, expected, value].inspect unless value.instance_of?(expected.result) && frozen == expected.frozen
  %i[upcase even?].each do |message|
    succeeds = begin
      value.public_send(message)
      true
    rescue NoMethodError => e
      raise unless e.receiver.equal?(value) && e.name == message
      false
    end
    raise source unless succeeds == (message == :upcase ? expected.result == String : expected.result == Integer)
  end
end

base = ["s", "+s", "s.dup", "s.clone", "+s.freeze", "[s].fetch(0)", '+"YQ=="']
nested = base.flat_map do |e|
  ["(#{e}).dup", "(#{e}).clone", "+(#{e}).freeze", "+(#{e})", "[#{e}].fetch(0)"]
end
expressions = (base + nested).uniq
expressions.product(["42", '"z"']).each { |expression, literal| run_case(expression, literal) }

unsupported = ["s.clone(freeze: false)", "s.tap { |x| x.freeze }", "s.class.new",
               "s&.dup", "[s].fetch(1)", "s.replace('x')", "(s.freeze; s)"]
unsupported.each do |expression|
  raise expression if predict(expression, Prism.parse("42").value.statements.body.first)
end
raise if predict("s", Prism.parse("helper").value.statements.body.first)
puts "#{expressions.size} expressions x 2 bodies x 2 messages, #{unsupported.size + 1} declined"
