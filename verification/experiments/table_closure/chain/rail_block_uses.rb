# frozen_string_literal: true

require_relative "direct_summary"

module Chain
  module RailBlockUses
    def self.audit(graph,targets,blocks,paid)
      uses = Hash.new { |h,k| h[k] = Set.new }
      relaxed = Graph.new
      graph.rows.each do |id,edges|
        relaxed.rows[id] = edges.map do |edge|
          if targets.include?(id) && edge.source != id && blocks.include?(edge.source) && edge.kind != :gate
            kind = edge.requires.include?(:free_result) ? :receiver : :copy
            uses[edge.source] << kind
          end
          blocks.include?(id) && edge.stop ? edge.with(stop:nil,literal: :optimistic) : edge
        end
      end
      known = Minimum.new(graph).close(paid)
      gain = (Minimum.new(relaxed).close(paid) - known) & targets
      groups = {all:blocks,paid:blocks & paid,direct:gain & blocks,extra:gain - blocks,
                pending:blocks - known - gain}
      blocks.each do |id|
        label = uses[id].empty? ? :no_user : uses[id].one? ? uses[id].first : :both
        (groups[label] ||= Set.new) << id
      end
      groups
    end

    def self.syntax(tree,ids)
      roles = Hash.new { |h,k| h[k] = Set.new }
      ResponseRoute.nodes(tree).each do |parent|
        parent.compact_child_nodes.grep(Prism::CallNode).each do |call|
          discard = Prism::StatementsNode === parent && !parent.body.last.equal?(call)
          roles[call.name.to_s] << (discard ? :discard : :possible_use)
        end
      end
      ids.group_by do |id|
        next :non_method unless id.start_with?("m:")
        found = roles[id.partition(/[.#]/).last]
        found.empty? ? :absent : found.include?(:possible_use) ? :possible_use : :discard
      end
    end

    def self.report(data,raw,tables,projects,roots)

      selected = nil
      PaidLimits.measure(data,nil) { |keys| selected = keys }
      groups = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |row,i|
        graph,ids,_,_,missing = row
        scan = DirectSummary.new(tables.fetch(i),i)
        entries = raw.fetch(i)
        raise "population drift" unless DirectCensus.rows(row).keys.to_set == entries.keys.to_set
        blocks = entries.filter_map do |id,edges|
          id if edges.all? { |edge| edge[5] } && scan.row(id,edges).first == :rails
        end.to_set
        paid = selected.filter_map { |app,id| id if app == i }.to_set
        targets = (ids - missing).to_set & Minimum.new(graph).inputs.keys
        result = audit(graph,targets,blocks,paid)
        tree = Prism.parse(Input.read(roots.fetch(i)))
        raise "invalid source" unless tree.success?
        syntax(tree.value,result.fetch(:no_user,Set.new)).each do |label,values|
          values.each { |id| groups[[:syntax,label]] << [i,id] }
        end
        result.each do |key,values|
          values.each { |id| groups[key] << [i,id] }
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,values| p [key,CohortCurve.counts(values,masks)] }
    end
  end
end
