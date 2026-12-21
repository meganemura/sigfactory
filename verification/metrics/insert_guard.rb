# frozen_string_literal: true

require "active_record"
require "prism"

class ReplayClaim < ActiveRecord::Base
end

module InsertGuard
  def self.compare(config, lines)
    ActiveRecord::Base.establish_connection(config)
    ReplayClaim.connection.create_table(:replay_claims)
    ReplayClaim.reset_column_information
    [false, true].each_with_index do |returning, i|
      [true, false].each do |won|
        result = ReplayClaim.insert({id: i + 1}, returning: returning ? [:id] : false)
        {truthy: !!result, returned: !result.empty?, affected: result.affected_rows == 1}.each do |guard, actual|
          lines << "#guard fires .#{guard} #{returning} #{won} == #{actual}"
        end
      end
    end
    batches(lines)
  ensure
    ActiveRecord::Base.connection_pool.disconnect!
  end

  def self.batches(lines)
    inputs = (1..3).flat_map { |n| [1, 2].repeated_permutation(n).to_a }
    [[], [1], [2], [1, 2]].product(inputs).each do |seen, keys|
      ReplayClaim.delete_all
      ReplayClaim.insert_all!(seen.map { |id| {id: id} }) unless seen.empty?
      result = ReplayClaim.insert_all(keys.map { |id| {id: id} }, returning: [:id])
      ids = result.rows.map { |row| Integer(row.fetch(0)) }.sort
      raise unless ids == (keys.uniq - seen).sort
      raise unless result.affected_rows == ids.size
      lines << "#guard (batch #{seen} #{keys}).mergeSort == #{ids}"
    end
  end

  def self.census(root)
    files = Dir.glob(File.join(root, "{app,lib}/**/*.rb"))
    raise "empty manifest" if files.empty?
    files.flat_map do |file|
      result = Prism.parse_file(file)
      raise unless result.success?
      nodes = [result.value]
      nodes.each { |n| nodes.concat(n.compact_child_nodes) }
      nodes.grep(Prism::CallNode).filter_map do |call|
        next unless %i[insert insert_all].include?(call.name)
        args = call.arguments&.arguments
        first = args&.first
        single = case call.name
        when :insert then first.is_a?(Prism::HashNode)
        when :insert_all then first.is_a?(Prism::ArrayNode) && first.elements.one? &&
          first.elements.first.is_a?(Prism::HashNode)
        end
        [call.name, !!single]
      end
    end.tally
  end
end
