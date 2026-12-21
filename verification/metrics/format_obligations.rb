# frozen_string_literal: true

# Cross-tabulate independent obstacles. Prefix classes describe syntax,
# never proof of purity. Preserve lexical bindings by parsing whole defs.
require_relative "format_scope"

module FormatObligations
  def self.prefix(nodes)
    return :empty if nodes.empty?
    stack = nodes.dup
    kinds = []
    until stack.empty?
      node = stack.pop
      kinds << node.type
      stack.concat(node.children.grep(Parser::AST::Node))
    end
    if nodes.one? && nodes.first.type == :ivasgn && nodes.first.children.last.type == :send &&
       (kinds - %i[ivasgn send lvar ivar str int sym const self]).empty?
      return :ivar_call
    end
    return :control if (kinds & %i[return break next redo retry yield super zsuper rescue ensure]).any?
    return :block if (kinds & %i[block numblock itblock]).any?
    return :call if (kinds & %i[send csend]).any?
    :other
  end

  def self.tail(root, terminal)
    isolated = root.updated(nil, [root.children.first, root.children[1].updated(nil, []), terminal])
    arms = FormatOutput.extract(isolated)
    if arms
      tags = FormatOutput.infer(root)
      return :literal_uncovered unless tags && arms.all? { tags.include?(_1.last) }
      return :literal
    end
    return :other unless terminal.type == :block
    _, params, block = terminal.children
    slot = Sigfactory::FormatArms.block_parameter(params)
    return :other unless slot && block
    arms = block.type == :begin ? block.children : [block]
    names = arms.map do |arm|
      call = arm.type == :block ? arm.children.first : arm
      return :other unless call.type == :send && call.children.size == 2
      receiver, name = call.children
      return :other unless receiver&.type == :lvar && receiver.children == [slot]
      name
    end
    return :other_selector unless names.all? { FormatOutput::KEYS.key?(_1) }
    :other_body
  end

  def self.reason(method)
    return unless FormatScope.reason(method)
    root = FormatOutput.parse(method.location.slice)
    return :unparsed unless root&.type == :def
    _, args, body = root.children
    statements = body.type == :begin ? body.children : [body]
    terminal = statements.last
    return :other_ast unless terminal.type == :block
    [prefix(statements[0...-1]), args.children.empty? ? :plain : :params, tail(root, terminal)].join("/").to_sym
  rescue Parser::SyntaxError
    :unparsed
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: format_obligations.rb ROOT..." if ARGV.empty?
  ARGV.each do |root|
    puts JSON.generate(YieldScope.measure(root, classifier: FormatObligations, unit: :terminal_respond_to))
  end
end
