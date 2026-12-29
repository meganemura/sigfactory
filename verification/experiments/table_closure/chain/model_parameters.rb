# frozen_string_literal: true

require_relative "entry_roles"
require_relative "guard_table"
require_relative "field_lookup"

module Chain
  class ModelParameters < Source
    def self.key(name)
      name.split("::").last.gsub(/([A-Z]+)([A-Z][a-z])/,'\1_\2').gsub(/([a-z0-9])([A-Z])/,'\1_\2').downcase
    end

    def self.names(root)
      names = Set.new
      Dir.glob(File.join(root,"app/models/**/*.rb")).each do |file|
        tree = Prism.parse_file(file)
        next unless tree.success?
        ResponseRoute.nodes(tree.value).grep(Prism::ClassNode).each do |node|
          next unless %w[ApplicationRecord ActiveRecord::Base].include?(node.superclass&.slice&.delete_prefix("::"))
          names << file.delete_prefix("#{root}/app/models/").delete_suffix(".rb") if node.constant_path.slice.split("::").last.then { |n| key(n) == File.basename(file,".rb") }
        end
      end
      names.group_by { |path| File.basename(path) }.select { |_,paths| paths.one? }.keys.to_set
    end

    def survey(root,row,dir)
      index = JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules")
      models = index.select { |_,info| info["class"] && info["objects"]&.include?("ActiveRecord::Base") }
        .keys.reject(&:empty?).group_by { |name| ModelParameters.key(name) }
      names = ModelParameters.names(root)
      scan(Prism.parse(Input.read(root)).value)
      table = GuardTable.new(row).solve(max_classes:Float::INFINITY)
      open = table.sources.keys.to_set - table.values.keys
      defs.flat_map do |key,nodes|
        next [] unless nodes.one? && (params = nodes.first.parameters)
        params.compact_child_nodes.filter_map do |param|
          next unless %i[required_parameter_node required_keyword_parameter_node].include?(param.type)
          id = parameter_id(key,param.name)
          next unless open.include?(id) && names.include?(param.name.to_s)
          matches = models.fetch(param.name.to_s,[])
          messages = EntryRoles.messages(nodes.first,param)
          state = if !matches.one? then :ambiguous
                  elsif messages.empty? then :no_use
                  elsif messages.all? { |m| FieldLookup.first(index,["::#{matches.first}",false,m.to_s])[1] }
                    :visible
                  else :gap
                  end
          [id,state]
        end
      end.to_h
    end

    def self.report(data,pairs,dirs)
      sets = data.map.with_index { |row,i| new.survey(pairs[i].first,row,dirs[i]) }
      [0,4].each do |n|
        base,followers = PaidLimits.measure(data,nil,reserved:n)
        outside = sets.flat_map.with_index { |set,i| set.reject { |key,_| (base.include?([i,key]) || followers.include?([i,key])) }.values }
        p reserved: n, total: sets.flat_map(&:values).tally, outside: outside.tally
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(3).map { |root,project,_| [root,project] }
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::ModelParameters.report(data,pairs,ARGV.each_slice(3).map(&:last))
end
