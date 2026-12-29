# frozen_string_literal: true

require_relative "indirect_entries"
require_relative "entry_limits"

module Chain
  class EntryRoles < Source
    def self.messages(node,param)
      return [] unless %i[required_parameter_node optional_parameter_node required_keyword_parameter_node optional_keyword_parameter_node].include?(param.type)
      return [] unless node.body
      nodes = ResponseRoute.nodes(node.body)
      return [] if nodes.any? { |n| n.type.to_s.match?(/local_variable.*(write|target)|call_target/) && n.respond_to?(:name) && n.name == param.name }
      nested = nodes.select { |n| %i[block_node lambda_node def_node class_node module_node singleton_class_node].include?(n.type) }.flat_map { |n| ResponseRoute.nodes(n) }.to_set
      nodes = nodes.reject { |n| nested.include?(n) }
      nodes.grep(Prism::CallNode).filter_map do |call|
        recv = call.receiver
        next unless Prism::LocalVariableReadNode === recv && recv.depth.zero? && recv.name == param.name
        next if call.safe_navigation? || %i[send public_send __send__].include?(call.name)
        call.name
      end.uniq
    end

    def survey(root,project,row)
      tree = Prism.parse(Input.read(root)).value
      scan(tree)
      refs = IndirectEntries.references(tree)
      views = EntryLimits.words(root,"app/views/**/*.{erb,haml,slim,builder,jbuilder}")
      routes = EntryLimits.words(root,"config/routes*.rb")
      dir = File.join(project,".sigfactory")
      mods = JSON.parse(File.read(File.join(dir,"cache/lookup-5.json"))).fetch("modules")
      actions = CohortCurve.actions(JSON.parse(File.read(File.join(dir,"facts.json"))).fetch("controllers"),mods)
      index = {}
      defs.each do |key,nodes|
        next unless nodes.one?
        owner,_,name = key
        chain = mods.dig(owner.delete_prefix("::"),"objects") || []
        role = if actions.include?(method_id(key)) then :action
               elsif name == "perform" && chain.include?("ActiveJob::Base") then :job
               elsif chain.include?("ActionMailer::Base") then :mailer
               elsif refs[name].include?(:callback) then :callback_name
               elsif name == "matches?" && routes.include?("constraints") then :route_candidate
               elsif views.include?(name) then :view_word
               else :unmatched
               end
        node = nodes.first
        node.parameters&.compact_child_nodes&.each do |param|
          next unless param.respond_to?(:name) && param.name
          index[parameter_id(key,param.name)] = [role,!self.class.messages(node,param).empty?]
        end
      end
      graph,ids,_,_,missing = row
      ids.grep(/^p:/).filter_map do |id|
        stop = graph.rows.fetch(id,[]).filter_map(&:stop).find { |s| %i[parameter_shape no_visible_call].include?(s) }
        [stop,*index.fetch(id,[:unindexed,false]),missing.include?(id)] if stop
      end
    end

    def self.report(data,pairs)
      rows = data.zip(pairs).flat_map { |row,pair| new.survey(*pair,row) }
      p rows.select { |r| r.first == :no_visible_call }.map { |r| r[1] }.tally
      p rows.map { |stop,_,used,missing| [stop,used,missing] }.tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::EntryRoles.report(data,runs,pairs)
end
