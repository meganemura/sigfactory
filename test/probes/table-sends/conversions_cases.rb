# frozen_string_literal: true

# A conversion, reflection or an earlier binding can change the dispatched method.
QQ = "class Q\n  def get = 1\n  def one(*value) = value\nend\n"
W = ->(body, more = "") { "#{QQ}class Way\n  #{body}\nend\n#{more}\n" }
G = ->(how) { "Q.new.then { |q| Way.new.go(q, #{how}, \"def self.get = 'x'\"); q.get }" }
SEND = "def go(on, how, value) = on.send({ a: :one }[how], value)"
CASES = [
 ["to_str", W[SEND, "class NilClass; def to_str = 'instance_eval'; end"], G[":zz"]],
 ["arity", W["def go(how) = Q.instance_method(how).arity", "class UnboundMethod; def arity = bind_call($q, $given); end"], "$q = Q.new; $given = \"def self.get = 'x'\"; Way.new.go(:instance_eval); $q.get"],
 ["binding", W["def go(on, how, value)\n    name = { a: :one }[how]\n    send(:binding).local_variable_set(:name, :instance_eval)\n    on.send(name, value)\n  end"], G[":a"]],
 ["ENV early", W["def go(on, how, value) = on.send(ENV[how], value)\n  ENV['a'] = 'instance_eval'\n  LATE = Q.new.tap { |q| new.go(q, 'a', \"def self.get = 'x'\") }\n  ENV = { 'a' => :one }.freeze"], "Way::LATE.get"],
].map { |name, source, expression| [name, source, expression, "Q#get"] }.freeze
