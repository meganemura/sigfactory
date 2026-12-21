# frozen_string_literal: true

require "active_record"
require "prism"

class ReplayClaim < ActiveRecord::Base
end

class ReplayPair < ActiveRecord::Base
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
    pairs(lines)
    observations(lines)
    prefix_witness(lines)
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

  # Keep adapter order for the caller, require only permutation in Lean.
  def self.observations(lines)
    a, b = [1,1,0], [2,2,0]
    columns = %i[id alternate payload]
    attrs = ->(xs) { xs.map { |x| columns.zip(x).to_h } }
    literal = ->(xs) { "[" + xs.map { |x| "⟨#{x.join(",")}⟩" }.join(",") + "]" }
    [[], [a], [b], [a,b]].each do |initial|
      results = [[a,b], [b,a]].map do |inputs|
        ReplayPair.delete_all
        ReplayPair.insert_all!(attrs.call(initial)) unless initial.empty?
        result = ReplayPair.insert_all(attrs.call(inputs), returning: [:id])
        ids = result.rows.map { |row| Integer(row.fetch(0)) }
        raise unless ReplayPair.order(:id).pluck(*columns) == [a,b]
        raise unless result.affected_rows == ids.size
        lines << "#guard decide ((#{ids} : List Nat).Perm ((winners #{literal.call(initial)} #{literal.call(inputs)}).map Entry.id))"
        ids
      end
      raise unless results.map(&:sort).uniq.one?
      puts "#{ReplayPair.connection.adapter_name} initial=#{initial.size} first differs=#{results.map(&:first).uniq.size > 1}"
    end
  end

  def self.pairs(lines)
    ReplayPair.connection.create_table(:replay_pairs) do |t|
      t.integer :alternate, null: false, index: {unique: true}
      t.integer :payload, null: false
    end
    ReplayPair.reset_column_information
    columns = %i[id alternate payload]
    entries = [[1, 1, 1], [1, 1, 2], [2, 1, 3], [1, 2, 4], [2, 2, 5]]
    literal = ->(xs) { "[" + xs.map { |x| "⟨#{x.join(",")}⟩" }.join(",") + "]" }
    entries.repeated_permutation(3) do |inputs|
      ReplayPair.delete_all
      rows = inputs.map { |x| columns.zip(x).to_h }
      result = ReplayPair.insert_all(rows, returning: columns)
      stored = ReplayPair.order(:id).pluck(*columns)
      raise unless result.rows.sort == stored && result.affected_rows == stored.size
      lines << "#guard (#{literal.call(inputs)}.foldl accept []).mergeSort (fun a b => a.id <= b.id) == #{literal.call(stored)}"
    end
  end

  # Replay the source-pair test under both initial tables.
  def self.prefix_witness(lines)
    columns = %i[id alternate payload]
    a, b, c = [1,1,0], [2,2,0], [1,2,0]
    literal = ->(xs) { "[" + xs.map { |x| "⟨#{x.join(",")}⟩" }.join(",") + "]" }
    [[], [[1_000_000_000,1,0]]].each do |initial|
      outcomes = [[a,c,b], [a,b,c]].map do |inputs|
        ReplayPair.delete_all
        ReplayPair.insert_all!(initial.map { |x| columns.zip(x).to_h }) unless initial.empty?
        ReplayPair.insert_all(inputs.map { |x| columns.zip(x).to_h })
        stored = ReplayPair.order(:id).pluck(*columns)
        lines << "#guard (#{literal.call(inputs)}.foldl accept #{literal.call(initial)}).mergeSort (fun a b => a.id <= b.id) == #{literal.call(stored)}"
        stored
      end
      raise unless (outcomes.first == outcomes.last) == initial.empty?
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
