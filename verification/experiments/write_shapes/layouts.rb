# frozen_string_literal: true

require "parser/ruby34"

def check_target(node, type)
  raise unless node.type == type && node.children.first.is_a?(Symbol)
  raise unless node.frozen? && node.children.frozen? && node.children.equal?(node.children)
end

{ "item" => :lvasgn, "@item" => :ivasgn }.each do |name, type|
  plain = Parser::Ruby34.parse("#{name} = 1")
  check_target(plain, type)
  raise unless plain.children.fetch(1).type == :int

  target = Parser::Ruby34.parse("#{name}, other = 1, 2").children.first.children.first
  check_target(target, type)
  raise unless target.children.one?

  { "||=" => :or_asgn, "&&=" => :and_asgn, "+=" => :op_asgn }.each do |op, kind|
    root = Parser::Ruby34.parse("#{name} #{op} 1")
    raise unless root.type == kind && root.children.last.type == :int
    raise unless root.children.size == (kind == :op_asgn ? 3 : 2)
    raise if kind == :op_asgn && root.children[1] != :+

    check_target(root.children.first, type)
    raise unless root.children.first.children.one?
  end
end
puts "layouts=10"
