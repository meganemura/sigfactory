# frozen_string_literal: true

require_relative "direct_kinds"

module Chain
  class DirectSummary < DirectKinds
    EXPRESSIONS = {
      yield_node: :block_result, self_node: :self_value,
      constant_read_node: :constant, constant_path_node: :constant,
      super_node: :super_call, forwarding_super_node: :super_call,
      case_node: :control, begin_node: :control, rescue_modifier_node: :control,
      it_local_variable_read_node: :block_argument, float_node: :literal,
      multi_write_node: :assignment, index_or_write_node: :assignment,
      call_or_write_node: :assignment, numbered_reference_read_node: :match_capture
    }.freeze

    # All recorded instance and singleton entries must identify the
    # same original app definition. Unrecorded dispatch stays unknown.
    def application_candidate(name)
      @recorded ||= Hash.new { |hash,k| hash[k] = Set.new }.tap do |index|
        @table.each_value do |entry|
          %w[methods own].each do |side|
            entry.fetch(side,{}).each { |key,info| index[key] << info }
          end
        end
      end
      hits = @recorded[name]
      return unless hits.size == 1
      info = hits.first
      return unless Array === info && info[0].to_s.start_with?("/runbox/app/") &&
                    Integer === info[1] && info[2] == name
      info
    end

    def classify(id,edge)
      reason,type,span = edge
      if reason == :expression && EXPRESSIONS.key?(type)
        return [EXPRESSIONS.fetch(type),:derive,[@app,span]]
      end
      prior = super
      if prior[0,2] == [:unknown,:receiver] && (info = application_candidate(edge[3]))
        return [:app_receiver,:derive,[@app,info]]
      end
      prior
    end

    def row(id,edges)
      result = super
      return result unless result[0,2] == [:unknown,:mixed]
      parts = edges.map { |edge| classify(id,edge) }
      return result unless parts.all? { |_,route,_| route == :derive }
      [:derived_join,:derive,parts.map(&:last).uniq]
    end

    def self.coverage(rows)
      frequency = rows.flat_map { |sources| sources.uniq }.tally
      ranked = frequency.keys.sort_by { |source| [-frequency.fetch(source),JSON.generate(source)] }
      [ranked.size,*[10,50].map do |n|
        top = ranked.take(n).to_set
        rows.count { |sources| !sources.empty? && sources.all? { |key| top.include?(key) } }
      end]
    end

    def self.report(raw,tables,projects)
      rows = {}
      raw.each_with_index do |entries,i|
        scan = new(tables.fetch(i),i)
        entries.each { |id,edges| rows[[i,id]] = scan.row(id,edges) }
      end
      raise "population mismatch" unless rows.size == 1887
      groups = rows.group_by { |_,(kind,route,_)| kind == :unknown ? [:unknown,:pending] : [kind,route] }
      summary = groups.transform_values { |pairs| coverage(pairs.map { |_,row| row.last }) }
      routes = rows.values.group_by { |kind,route,_| kind == :unknown ? :pending : route }
      routes.each { |route,values| p [route,values.size,coverage(values.map(&:last))] unless route == :pending }
      p rows.values.filter_map { |kind,reason,_| reason if kind == :unknown }.tally
      statuses = projects.map { |project| inventory(project) }
      groups.sort_by { |_,pairs| -pairs.size }.each do |key,pairs|
        audit = pairs.map { |(i,id),_| statuses[i].fetch(id,[:absent]).first }.tally
        p [key,pairs.size,key.first == :unknown ? nil : summary.fetch(key),
           %i[typed interface void untyped absent].map { |status| audit.fetch(status,0) }]
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(4).to_a
  runs,scans = inputs.map { |root,project,_,_| Chain::DirectCensus.collect_flow(root,project) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  raw = data.map.with_index do |row,i|
    Chain::DirectCensus.rows(row).transform_values { |edges| edges.map { |edge| scans[i].describe(edge) } }
  end
  tables = inputs.map { |_,_,dir,_| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::DirectSummary.report(raw,tables,inputs.map(&:last))
end
