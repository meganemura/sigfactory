# frozen_string_literal: true

require_relative "direct_summary"
require_relative "format_callbacks"
require_relative "callback_exits"

module Chain
  class RailCallbackRoles < DirectSummary
    def self.role(call)
      return :unknown unless call && Prism::BlockNode === call.block
      return :control if CallbackExits.control?(call)
      case call.name
      when :respond_to
        forms = FormatCallbacks.scan(call)
        return :bare if forms.uniq == [:bare]
        return :selected if forms.any? && (forms - [:bare,:send,:literal,:unknown]).empty?
        :unknown
      when :transaction,:uncached,:set then :yielded
      when :create,:find_or_create_by then :record
      when :find_each then :batch
      else :unknown
      end
    end

    def self.report(raw,tables,projects,roots)
      groups = Hash.new { |h,k| h[k] = Set.new }
      sites = Hash.new { |h,k| h[k] = Set.new }
      raw.each_with_index do |entries,i|
        scan = new(tables.fetch(i),i)
        parsed = Prism.parse(Input.read(roots.fetch(i)))
        raise "parse failure" unless parsed.success?
        calls = ResponseRoute.nodes(parsed.value).grep(Prism::CallNode).group_by do |node|
          [node.location.start_offset,node.location.end_offset]
        end
        entries.each do |id,edges|
          next unless edges.all? { |edge| edge[5] } && scan.row(id,edges).first == :rails
          labels = edges.map do |edge|
            matches = calls.fetch(edge[2],[]).select { |node| node.name.to_s == edge[3] }
            role(matches.one? ? matches.first : nil)
          end.uniq
          label = labels.one? ? labels.first : :mixed
          groups[label] << [i,id]
          edges.each { |edge| sites[label] << [i,edge[2]] }
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks),sites[key].size] }
    end
  end
end
