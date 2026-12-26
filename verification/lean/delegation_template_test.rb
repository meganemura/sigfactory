# frozen_string_literal: true

require "digest"
require_relative "selector_replay"
require_relative "forwarding_site"

module DelegationTemplate
  extend self
  SHA256 = "ecac12083bc8c61ac3e66898a99f5f2c30c3cb3b06afd438a7611f7fea23b00b"

  def only(list)
    raise ArgumentError unless list.one?
    list.first
  end

  def slot(node, depth)
    return ".other" unless node.is_a?(Prism::LocalVariableReadNode) && node.depth == depth
    { method: ".selector", args: ".positionals", kwargs: ".keywords", block: ".block" }.fetch(node.name, ".other")
  end

  def extract(text)
    result = Prism.parse(text)
    raise ArgumentError unless result.success?
    nodes = []
    pending = [result.value]
    until pending.empty?
      node = pending.pop
      nodes << node
      pending.concat(node.compact_child_nodes)
    end
    gen = only(nodes.grep(Prism::DefNode).select { _1.name == :generate_method })
    body = []
    ForwardingSite.nodes(gen) { body << _1 }
    holes = []
    template = only(body.grep(Prism::InterpolatedStringNode)).parts.map do |part|
      if part.is_a?(Prism::StringNode)
        part.unescaped
      else
        holes << slot(only(part.statements.body), 3)
        "placeholder"
      end
    end.join
    expected = "def placeholder(...)\n  scoping { model.placeholder(...) }\nend\n"
    raise ArgumentError unless template == expected && holes.size == 2 && Prism.parse(template).success?
    calls = body.grep(Prism::CallNode)
    define = only(calls.select { _1.name == :define_method })
    raise ArgumentError unless define.block.parameters.slice == "|*args, **kwargs, &block|"
    scoped = only(define.block.body.body)
    raise ArgumentError unless ForwardingSite.simple?(scoped, :scoping) && !scoped.block.parameters
    send = only(scoped.block.body.body)
    raise ArgumentError unless send.name == :public_send && !send.safe_navigation? &&
      ForwardingSite.simple?(send.receiver, :model) && !send.receiver.block
    name, args, keys = send.arguments.arguments
    raise ArgumentError unless send.arguments.arguments.size == 3 && args.is_a?(Prism::SplatNode) &&
      keys.is_a?(Prism::KeywordHashNode) && only(keys.elements).is_a?(Prism::AssocSplatNode)
    parts = [slot(only(define.arguments.arguments), 1), slot(name, 3), slot(args.expression, 1),
             slot(keys.elements.first.value, 1), slot(send.block.expression, 1)]
    [".named #{holes.join(' ')}", ".reflective #{parts.join(' ')}"]
  end

  def run(text)
    raise ArgumentError, "unreviewed Rails source" unless Digest::SHA256.hexdigest(text) == SHA256
    named, reflective = extract(text)
    lines = ["import DelegationTemplate", "open Sigfactory.DelegationTemplate",
             "#guard check (#{named})", "#guard check (#{reflective})"]
    ["method, *args", "*args, **kwargs", "**kwargs, &block", "&block) }"].zip(
      ["args, *args", "*kwargs, **kwargs", "**args, &block", "&args) }"]
    ).each do |from, to|
      altered = text.lines.map { |line| line.include?("model.public_send(method, *args") ? line.sub(from, to) : line }.join
      lines << "#guard !check (#{extract(altered).last})"
    end
    ['def #{method}', 'model.#{method}'].each do |part|
      altered = text.sub(part, part.sub("method", "owner"))
      lines << "#guard !check (#{extract(altered).first})"
    end
    SelectorReplay.verify(lines)
    puts "Two template checks and six mutations passed"
  end
end

if $PROGRAM_NAME == __FILE__
  # The file is Active Support's delegation.rb of the one reviewed version.
  if ARGV.empty?
    puts "skipped: name the delegation.rb whose SHA-256 is #{DelegationTemplate::SHA256}"
  else
    DelegationTemplate.run(File.binread(ARGV.fetch(0)))
  end
end
