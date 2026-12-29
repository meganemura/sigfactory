# frozen_string_literal: true

require_relative "response"

# Link a root to a unique source expression. Share only the question of
# whether a local value is present. Never assume successive queries agree.
module NilSites
  module_function

  def value_origins(tree)
    origins = {}
    ResponseRoute.nodes(tree).grep(Prism::StatementsNode).each do |sequence|
      active = {}
      sequence.body.each do |stmt|
        parts = ResponseRoute.nodes(stmt)
        if parts.any? { |node| node.is_a?(Prism::StatementsNode) || node.is_a?(Prism::LambdaNode) ||
                              node.is_a?(Prism::BlockNode) || node.is_a?(Prism::DefNode) ||
                              (node.is_a?(Prism::CallNode) && %i[eval binding local_variable_set].include?(node.name)) ||
                              (!node.equal?(stmt) && node.class.name.match?(/WriteNode|TargetNode/)) }
          active.clear
        elsif stmt.is_a?(Prism::LocalVariableWriteNode) && stmt.depth.zero?
          active[stmt.name] = stmt.location.start_offset
        elsif stmt.is_a?(Prism::CallNode)
          parts.grep(Prism::LocalVariableReadNode).each do |read|
            next unless read.depth.zero? && active.key?(read.name)
            origins[read.location.start_offset] = active.fetch(read.name)
          end
        else
          active.clear
        end
      end
    end
    origins
  end

  def index(source)
    parsed = Prism.parse(source)
    raise "Incomplete source" unless parsed.success? && !parsed.data_loc
    calls = ResponseRoute.nodes(parsed.value).grep(Prism::CallNode).select(&:message_loc)
    [calls.group_by { |c| [c.message_loc.start_line, c.message_loc.start_character_column, c.name.to_s] },
     value_origins(parsed.value)]
  end

  def link(root, rows)
    cache = {}
    rows.filter_map do |row|
      match = row.fetch("premise").match(/\AType `([^`]+)` does not have method `([^`]+)`\z/)
      next unless match
      nullable = match[1].match?(/(?:\A|[ (|])nil(?:\z|[ )|])/)
      path, line, column = row.fetch("site").split(":")
      key = nil
      kind = :unresolved
      if path.match?(%r{\A(?:test|spec)/[\w./-]+\.rb\z}) && !path.split("/").include?("..")
        calls, origins = cache[path] ||= index(File.read(File.join(root, path)))
        candidates = calls.fetch([Integer(line), Integer(column), match[2]], [])
        if candidates.one?
          receiver = candidates.first.receiver
          kind = receiver.class.name
          offset = origins[receiver.location.start_offset] if receiver.is_a?(Prism::LocalVariableReadNode)
          key = [path, offset, match[1]] if offset && nullable
        end
      end
      { id: row.fetch("id"), site: row.fetch("site"), kind: kind, nullable: nullable, origin: key }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require_relative "withdrawal"
  project, input, output = ARGV
  rows = NilSites.link(project, Withdrawal.premises(input))
  grouped = rows.select { _1[:origin] }.group_by { _1[:origin] }
  p sites: rows.size, kinds: rows.map { _1.values_at(:nullable, :kind) }.tally
  p sizes: grouped.values.map(&:size).tally, shared: grouped.values.sum { _1.size - 1 }
  File.open(output, File::WRONLY | File::CREAT | File::EXCL, 0600) { _1.puts JSON.generate(rows) }
end
