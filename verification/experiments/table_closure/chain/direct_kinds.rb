# frozen_string_literal: true

require_relative "direct_census"

module Chain
  class DirectKinds
    # Category proposals only. A recorded owner is not a dispatch proof.
    RAILS = /\A(?:action(?:cable|mailbox|mailer|pack|text|view)|active(?:job|model|record|storage|support)|railties|rails)-\d/
    DYNAMIC = %w[eval class_eval module_eval instance_eval send public_send __send__
                 method_missing define_method define_singleton_method].freeze
    LOCAL = {container: :container,local_binding: :local,complex_store: :field_write,
             memoization: :cached_value,control_flow: :control,
             parameter_shape: :formal_binding,argument_shape: :actual_binding}.freeze

    def initialize(table,app)
      @table = table
      @app = app
    end

    def classify(id,edge)
      reason,type,span,name,dest,block = edge
      site = [@app,span || id]
      return [:unseen_formal,:check,[@app,id]] if reason == :no_visible_call
      return [LOCAL[reason],:derive,site] if LOCAL.key?(reason)
      return [:unknown,reason,site] unless type == :call_node
      return [:dynamic,:check,site] if DYNAMIC.include?(name)
      return [:unknown,:receiver,site] unless dest
      kind,owner,info = FieldLookup.first(@table,dest)
      return [:unknown,kind,site] unless owner
      return [:unknown,:alias,site] unless info[2] == owner.last
      return [:app_method,:derive,[@app,owner]] if kind == :app
      return [:unknown,:provider,site] unless kind == :gem
      package = info.first.split("/gems/").last.split("/").first
      return [:unknown,:package,site] unless package.match?(/-\d/)
      return [:external_input,:check,site] if owner == ["::ActionController::StrongParameters",false,"params"]
      family = package.match?(RAILS) ? :rails : :gem
      [family,:contract,[package,owner,block]]
    end

    def row(id,edges)
      parts = edges.map { |edge| classify(id,edge) }
      kinds = parts.map { |part| part.take(2) }.uniq
      return [:unknown,:mixed,[]] unless kinds.one?
      [*kinds.first,parts.map(&:last).uniq]
    end

    def self.report(raw,tables,projects)
      rows = {}
      raw.each_with_index do |entries,i|
        scan = new(tables.fetch(i),i)
        entries.each { |id,edges| rows[[i,id]] = scan.row(id,edges) }
      end
      raise "population mismatch" unless rows.size == 1887
      p rows.values.map { |kind,method,_| [kind,method] }.tally
      p classified: rows.values.count { |kind,*| kind != :unknown }
      statuses = projects.map { |project| inventory(project) }
      p rows.keys.map { |i,id| statuses[i].fetch(id,[:absent]).first }.tally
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
  Chain::DirectKinds.report(raw,tables,inputs.map(&:last))
end
