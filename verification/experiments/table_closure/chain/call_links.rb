# frozen_string_literal: true

require_relative "link_gain"

module Chain
  class CallLinks < OccurrenceCut
    attr_reader :shapes

    def build
      @shapes = {}.compare_by_identity
      super
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      if expr.is_a?(Prism::CallNode)
        graph.rows.fetch(target).drop(first).each do |e|
          next unless %i[complex_call receiver external_call].include?(e.stop)
          @shapes[e] ||= self.class.shape(expr, e.stop)
        end
      end
      result
    end

    def self.shape(call, reason)
      if reason == :receiver
        return :indexed_read if call.name == :[]
        return :operator if call.name.to_s.match?(/\A[^a-zA-Z_]/)
        return :chained_receiver if call.receiver.is_a?(Prism::CallNode)
        return :other_receiver
      end
      if reason == :external_call
        return :exception if %i[raise fail].include?(call.name)
        return :response if %i[head redirect_to render send_file].include?(call.name)
        return :other_external
      end
      return :safe_send if call.safe_navigation?
      return :writer if call.attribute_write?
      return :forwarded_block if call.block.is_a?(Prism::BlockArgumentNode)
      case call.name
      when :transaction, :with_lock then :transaction
      when :respond_to then :format
      when :map, :collect, :filter_map then :mapped_elements
      when :select, :reject, :filter then :filtered_collection
      when :link_to, :form_with, :button_to then :view_helper
      else :other_block
      end
    end

    def self.read(root, project)
      extract(root, project) do |scan, graph, _, ids, extra, demands|
        g = InputCut.project(graph, ids, extra, demands)
        options = {}
        g.rows.each do |id, edges|
          options[id] = edges.select(&:stop).map do |e|
            scan.hidden.fetch(e, {}).select { |key, _| key != id && g.rows.key?(key) }
          end
          g.rows[id] = edges.map { |e| scan.shapes.key?(e) ? e.with(stop: scan.shapes.fetch(e)) : e }
        end
        [g, options]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::CallLinks.read(*_1) }
  Chain::LinkGain.report(runs, pairs.map(&:last))
end
