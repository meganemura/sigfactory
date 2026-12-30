# frozen_string_literal: true

require_relative "product_baseline"

module Chain
  # Optimistic completion of missing *inputs* to the existing equations.
  # Never use a receiver's class as the result type of a message.
  class ProductIdeals
    AXES = %i[receiver caller context result].freeze
    CALL = %i[receiver external_call external_constructor complex_call].freeze

    def self.reason(edge,axes,with_a)
      receiver = edge.requires.include?(:free_result) || edge.message || edge.stop == :receiver
      return :ideal_receiver if receiver && with_a && axes.include?(:receiver)
      return :ideal_result if axes.include?(:result) && (receiver || CALL.include?(edge.stop))
      return :ideal_caller if axes.include?(:caller) && edge.stop == :no_visible_call
      return :ideal_context if axes.include?(:context) && %i[argument_shape parameter_shape].include?(edge.stop)
    end

    def self.build(row,inventory,axes,with_a,seed_product: true)
      g,ids,extra,fees,gaps = row
      copy = Graph.new
      available = Set.new
      # A named method result is a location itself. Supply it once, never
      # count that location, and keep the original gates on all its clients.
      named = Set.new
      if axes.include?(:result)
        g.rows.each_value do |edges|
          edges.each do |e|
            next unless e.source&.start_with?("m:") && !e.requires.include?(:free_result)
            next unless inventory[e.source]&.first == :untyped
            named << e.source
          end
        end
        named.subtract(gaps)
        named.delete_if { |k| g.rows.fetch(k,[]).all? { |e| e.literal && Graph.exact?(e.literal.to_s) } }
      end
      g.rows.each do |id,edges|
        if named.include?(id)
          copy.add(id,:oracle,literal: :ideal_result,requires: [:ideal_result])
          next
        end
        if extra.include?(id) && axes.include?(:result) && edges.any?(&:stop)
          copy.add(id,:oracle,literal: :ideal_result,requires: [:ideal_result])
          available << id
          next
        end
        next if edges.empty?
        receiver = with_a && axes.intersect?(%i[receiver checks])
        edges.each do |e|
          if e.kind == :gate && receiver
            copy.add(id,:lookup,literal: :lookup_only,requires: [:ideal_receiver,:fixed_definitions])
          elsif (why = reason(e,axes,with_a))
            needs = [why]
            needs << :fixed_definitions if why == :ideal_receiver
            copy.add(id,:oracle,literal: why,requires: needs)
          elsif receiver && e.requires.include?(:dispatch)
            (copy.rows[id] ||= []) << e.with(requires: e.requires | [:ideal_receiver,:fixed_definitions])
          else
            (copy.rows[id] ||= []) << e
          end
        end
      end
      ProductBaseline.new([copy,ids,extra - available.to_a,fees,gaps],inventory,seed_product: seed_product)
    end

    def self.table(data,inventories,budget,seed_product: true)
      reserved = budget.zero? ? 0 : data.size
      if reserved.positive?
        checks = data.zip(inventories).map { |row,inv| build(row,inv,[:checks],true,seed_product: seed_product) }
        p seeded: seed_product, lookup_only: ProductBaseline.measure(checks,budget: budget).fetch(1).size
      end
      (0..AXES.size).each do |n|
        AXES.combination(n) do |axes|
          apps = data.zip(inventories).map { |row,inv| build(row,inv,axes,reserved.positive?,seed_product: seed_product) }
          excluded = apps.map do |app|
            direct = app.targets.select { |id| app.graph.rows.fetch(id,[]).any? { |e| e.kind == :oracle } }.to_set
            app.targets.subtract(direct)
            direct
          end
          witness = ProductBaseline.measure(apps,budget: budget,reserved: reserved)
          _,got, = witness
          direct = apps.each_with_index.sum do |app,i|
            paid = witness.first.filter_map { |j,k| k if j == i }
            probe = app.dup
            probe.instance_variable_set(:@targets,excluded[i])
            probe.replay(paid).size
          end
          p ProductBaseline.summary(apps,reserved: reserved,witness: witness) if axes.empty?
          p seeded: seed_product, budget: budget, axes: axes, gross: got.size + direct, direct: direct, downstream: got.size
          yield budget,axes,apps,witness if block_given?
        end
      end
    end
  end
end
