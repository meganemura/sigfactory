# frozen_string_literal: true

require "prism"
require "json"

# Recognize linear request/read pairs. Require both syntactic dominance
# and an exact declaration at both ends. The frame between them remains
# a hypothesis. Never supply a result to a read before the request.
module ResponseRoute
  RUNNER = "::ActionDispatch::Integration::Runner"
  REQUESTS = %i[get post put patch delete head options follow_redirect!].freeze
  BARRIERS = %i[reset! remove! open_session integration_session= instance_variable_set
                remove_instance_variable instance_eval send public_send __send__].freeze

  def self.nodes(tree)
    rows = []
    pending = [tree]
    until pending.empty?
      node = pending.pop
      rows << node
      pending.concat(node.compact_child_nodes)
    end
    rows
  end

  def self.key(node)
    [node.location.start_line, node.location.start_character_column, node.name.to_s]
  end

  def self.declarations(file)
    file.fetch("calls").select do |call|
      call["kind"] == "typed" && !call["receiver"] && call["receiver_type"] == "self" &&
        call["method_decls"] == ["#{RUNNER}##{call["method_name"]}"]
    end.map { |call| [*call.fetch("start").values_at("line", "column"), call["method_name"]] }.tally
  end

  def self.routes(source, file, locals: false)
    parsed = Prism.parse(source)
    return [] unless parsed.success? && !parsed.data_loc && file["status"] == "typed"

    known = declarations(file)
    nodes(parsed.value).grep(Prism::StatementsNode).flat_map do |statements|
      active = nil
      statements.body.flat_map do |stmt|
        parts = nodes(stmt)
        calls = parts.grep(Prism::CallNode)
        requests = calls.select { REQUESTS.include?(_1.name) }
        if !requests.empty?
          active = if requests == [stmt] && !stmt.receiver && !stmt.block && !stmt.safe_navigation? &&
                      known[key(stmt)] == 1
                     stmt.location.start_line
                   end
          next []
        end
        linear = stmt.is_a?(Prism::CallNode) || (locals && stmt.is_a?(Prism::LocalVariableWriteNode))
        if !active || !linear ||
           calls.any? { _1.block || BARRIERS.include?(_1.name) } ||
           parts.any? { _1.is_a?(Prism::StatementsNode) || _1.is_a?(Prism::LambdaNode) ||
                         _1.is_a?(Prism::DefNode) || (!_1.equal?(stmt) && _1.class.name.include?("WriteNode")) }
          active = nil
          next []
        end

        calls.filter_map do |call|
          next unless call.name == :response && call.slice == "response" && !call.receiver &&
                      !call.arguments && known[key(call)] == 1

          [active, call.location]
        end
      end
    end
  end

  def self.edit(source, routes)
    raise "Shadow name used" if source.include?("shopresp")
    copy = source.b
    routes.each do |_, loc|
      raise "Unexpected reader" unless copy[loc.start_offset...loc.end_offset] == "response"
      copy[loc.start_offset...loc.end_offset] = "shopresp"
    end
    raise "Bad rewrite" unless Prism.parse(copy).success?
    copy.force_encoding(source.encoding)
  end

  def self.collect(root, files, locals: false)
    files.filter_map do |file|
      path = file.fetch("path")
      next unless path.match?(%r{\A(?:test|spec)/[\w/.-]+\.rb\z}) && !path.split("/").include?("..")
      next unless file["status"] == "typed"
      source = File.read(File.join(root, path))
      matches = routes(source, file, locals: locals)
      next if matches.empty?
      [path, [matches, edit(source, matches)]]
    end.to_h
  end
end

if $PROGRAM_NAME == __FILE__
  root, document = ARGV
  files = JSON.parse(File.read(document)).fetch("files")
  edits = ResponseRoute.collect(root, files, locals: false)
  p files: edits.size, reads: edits.values.sum { _1.first.size }
end
