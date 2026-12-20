# frozen_string_literal: true

require "prism"
require "digest"

module FindingCandidates
  module_function

  def scan(root)
    Dir.glob("app/models/**/*.rb", base: root).flat_map do |file|
      extract(File.binread(File.join(root, file)), file)
    end
  end

  def extract(text, file)
    parsed = Prism.parse(text)
    raise "invalid Ruby in #{file}" unless parsed.success?
    parsed.value.statements.body.grep(Prism::ClassNode).flat_map do |owner|
      next [] unless owner.constant_path.is_a?(Prism::ConstantReadNode) && owner.body.is_a?(Prism::StatementsNode)

      owner.body.body.grep(Prism::DefNode).filter_map do |method|
        next if method.receiver || method.parameters || !method.body.is_a?(Prism::StatementsNode)
        nodes = method.body.body
        call = nodes.first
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
