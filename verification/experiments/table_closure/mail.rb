# frozen_string_literal: true

require "fileutils"
require "prism"
require "json"
require "rbs"

# A conditional experiment on view reads only. A nil argument can enter
# the method. It cannot reach mail if the ordinary send rejects nil.
module MailRoute
  module_function

  def direct(node, name)
    node.is_a?(Prism::CallNode) && node.name == name && !node.safe_navigation? && !node.block
  end

  def local?(node, name)
    node.is_a?(Prism::LocalVariableReadNode) && node.name == name && node.depth.zero?
  end

  def simple_subject?(node)
    case node
    when Prism::StringNode, Prism::ConstantReadNode then true
    when Prism::InterpolatedStringNode then node.parts.all? { simple_subject?(_1) }
    when Prism::EmbeddedStatementsNode
      node.statements&.body&.one? && simple_subject?(node.statements.body.first)
    when Prism::CallNode
      !node.block && !node.arguments && !node.safe_navigation? && simple_subject?(node.receiver)
    else false
    end
  end

  def checked?(source, owner, action, field)
    parsed = Prism.parse(source)
    return false unless parsed.success? && !parsed.data_loc
    body = parsed.value.statements.body
    return false unless body.one? && body.first.is_a?(Prism::ClassNode)
    klass = body.first
    return false unless klass.constant_path.slice == owner && klass.superclass&.slice == "ApplicationMailer"
    return false unless klass.body.is_a?(Prism::StatementsNode)
    definitions = klass.body.body
    return false unless definitions.all? { _1.is_a?(Prism::DefNode) && !_1.receiver }
    matches = definitions.select { _1.name.to_s == action }
    return false unless matches.one?
    method = matches.first
    return false unless method.body.is_a?(Prism::StatementsNode)
    params = method.parameters
    return false unless params && params.compact_child_nodes.one? &&
                        params.requireds.first.is_a?(Prism::RequiredParameterNode)

    name = params.requireds.first.name
    nodes = method.body.body
    return false unless nodes.size >= 2
    store = nodes.first
    return false unless store.is_a?(Prism::InstanceVariableWriteNode) && store.name.to_s == field && local?(store.value, name)
    nodes[1...-1].each do |stmt|
      return false unless stmt.is_a?(Prism::InstanceVariableWriteNode) && stmt.name != store.name
      call = stmt.value
      return false unless call.is_a?(Prism::CallNode) && local?(call.receiver, name) && !call.block && !call.arguments
    end
    send = nodes.last
    return false unless direct(send, :mail) && !send.receiver && send.arguments&.arguments&.one?
    options = send.arguments.arguments.first
    return false unless options.is_a?(Prism::KeywordHashNode)
    return false unless options.elements.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }
    keys = options.elements.map { _1.key.unescaped }
    return false unless keys == %w[to subject]
    return false unless simple_subject?(options.elements.last.value)
    to = options.elements.first.value
    direct(to, :email_address) && local?(to.receiver, name) && !to.arguments
  end

  def records(text)
    RBS::Parser.parse_signature(text).last.flat_map do |owner|
      owner.members.grep(RBS::AST::Members::InstanceVariable).map { [[owner.name.to_s, _1.name.to_s], _1.type] }
    end.to_h
  end
end

if $PROGRAM_NAME == __FILE__
  src, baseline, trial, subset, manifest, output = ARGV
  abort "Fresh destination required" if File.exist?(output)
  path = "sigfactory/_views.rbs"
  text = File.read(File.join(subset, path))
  known = MailRoute.records(text).merge(MailRoute.records(File.read(File.join(baseline, path))))
  hits = JSON.parse(File.read(manifest))
  count = 0
  MailRoute.records(File.read(File.join(trial, path))).each do |key, type|
    owner, name = key
    next if known.key?(key) || !owner.end_with?("Mailer")
    next unless type.is_a?(RBS::Types::Union) && type.types.size == 2 && type.types.any? { _1.is_a?(RBS::Types::Bases::Nil) }
    normal = type.types.grep(RBS::Types::ClassInstance).first
    next unless normal && normal.args.empty?
    routes = hits.select { _1.last(2) == key }.map(&:first).uniq
    next if routes.empty?
    next unless routes.all? do |file|
      match = %r{\Aapp/views/(\w+_mailer)/(\w+)\.(?:html|text)\.erb\.rb\z}.match(file)
      next false unless match
      source = File.read(File.join(src, "app/mailers/#{match[1]}.rb"))
      MailRoute.checked?(source, owner.delete_prefix("::Sigfactory::Views::"), match[2], name)
    end

    pattern = /^class #{Regexp.escape(owner)} < ::ActionView::Base$/
    raise "Missing or ambiguous owner" unless text.scan(pattern).one?
    text.sub!(pattern) { |header| "#{header}\n  #{name}: #{normal}" }
    count += 1
  end
  raise "No matching routes" if count.zero?
  MailRoute.records(text)
  FileUtils.cp_r(subset, output)
  File.write(File.join(output, path), text)
  puts "Conditional mail fields #{count}"
end
