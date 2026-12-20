# frozen_string_literal: true

require "prism"
require "digest"

module FindingCandidates
  module_function

  def scan(root, general: false)
    Dir.glob("app/models/**/*.rb", base: root).flat_map do |file|
      extract(File.binread(File.join(root, file)), file, general: general)
    end
  end

  def literal?(node)
    case node
    when Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode
      true
    else
      false
    end
  end

  # Translate only straight-line, effect-free expressions. Prism distinguishes
  # a local read from a bare call even when both have the same spelling.
  def steps_for(statements, args)
    bound = []
    steps = []
    (statements + args).each_with_index do |node, i|
      dst = nil
      if i < statements.size && node.is_a?(Prism::LocalVariableWriteNode)
        dst = node.name.to_s
        return unless dst.match?(/\A[a-z_]\w*\z/)
        node = node.value
      end
      if literal?(node)
        steps << (dst ? ["bind", dst] : ["literal"])
      elsif node.is_a?(Prism::LocalVariableReadNode) && bound.include?(node.name.to_s)
        steps << (dst ? ["copy", dst, node.name.to_s] : ["read", node.name.to_s])
      else
        return
      end
      bound << dst if dst
    end
    steps
  end

  def extract(text, file, general: false)
    parsed = Prism.parse(text)
    raise "invalid Ruby in #{file}" unless parsed.success?
    parsed.value.statements.body.grep(Prism::ClassNode).flat_map do |owner|
      next [] unless owner.constant_path.is_a?(Prism::ConstantReadNode) && owner.body.is_a?(Prism::StatementsNode)

      owner.body.body.grep(Prism::DefNode).filter_map do |method|
        next if method.receiver || method.parameters || !method.body.is_a?(Prism::StatementsNode)
        nodes = method.body.body
        call = nodes.first
        if general
          if general == :sequence
            next if nodes.one?
            position = nodes.index do |node|
              node.is_a?(Prism::CallNode) ||
                (node.is_a?(Prism::LocalVariableWriteNode) && node.value.is_a?(Prism::CallNode))
            end
            next unless position
            call = nodes[position]
            call = call.value if call.is_a?(Prism::LocalVariableWriteNode)
          else
            next unless nodes.one?
          end
          next unless call.is_a?(Prism::CallNode) && !call.block && !call.safe_navigation?
          next unless call.name.to_s.match?(/\A[a-z_]\w*[!?]?\z/)
          receiver = case call.receiver
                     when nil, Prism::SelfNode then "self"
                     when Prism::ConstantReadNode then call.receiver.name.to_s
                     end
          next unless receiver&.match?(/\A(?:self|[A-Z]\w*)\z/)
          args = call.arguments&.arguments || []
          index = args.index { _1.is_a?(Prism::CallNode) && _1.variable_call? }
          next unless index
          extra = {}
          if general == :sequence
            steps = steps_for(nodes.take(position), args.take(index))
            next unless steps
            extra = { "steps" => steps, "position" => position, "following" => nodes.size - position - 1 }
          else
            next unless args.take(index).all? { literal?(_1) }
          end
          read = args[index]
          next unless read.name.to_s.match?(/\A[a-z_]\w*\z/) && read.name != method.name
          next if args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

          next({ "key" => "#{owner.name}##{method.name}", "file" => file, "digest" => Digest::SHA256.hexdigest(text),
                 "definition" => method.location.start_line, "line" => read.location.start_line,
                 "outer" => "#{receiver}.#{call.name}", "index" => index, "arg" => read.name.to_s }.merge(extra))
        end
        next unless nodes.one? && call.is_a?(Prism::CallNode) && call.name == :join && !call.block &&
                    call.receiver.is_a?(Prism::ConstantReadNode) && call.receiver.name == :File && !call.safe_navigation?
        args = call.arguments&.arguments
        next unless args&.size == 2 && args.first.is_a?(Prism::StringNode)
        read = args.last
        next unless read.is_a?(Prism::CallNode) && read.variable_call? && read.name.to_s.match?(/\A[a-z_]\w*\z/)
        prefix = args.first.unescaped
        next unless prefix.ascii_only? && !prefix.include?("\0")

        { "key" => "#{owner.name}##{method.name}", "file" => file, "digest" => Digest::SHA256.hexdigest(text),
          "definition" => method.location.start_line, "line" => read.location.start_line,
          "join" => call.message_loc.start_line, "arg" => read.name.to_s, "prefix" => prefix }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require "json"
  mode = ARGV.delete("--sequence") ? :sequence : true
  abort "supply Rails application roots" if ARGV.empty?
  puts JSON.pretty_generate(ARGV.to_h do |root|
    abort "missing models in #{root}" unless File.directory?(File.join(root, "app/models"))
    [root, FindingCandidates.scan(root, general: mode)]
  end)
end
