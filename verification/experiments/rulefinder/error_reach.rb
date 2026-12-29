# frozen_string_literal: true

require_relative "reach"

class ErrorSurvey
  def initialize
    @parents = Hash.new { |h, k| h[k] = [] }
    @blocked = {}
    @rows = []
  end

  def visit(node, owner = nil, instance = false, parent = nil)
    case node
    when Prism::ClassNode
      owner = node.constant_path.slice
      @parents[owner] << node.superclass.slice if node.superclass
      instance = false
    when Prism::ModuleNode, Prism::SingletonClassNode
      owner = nil
      instance = false
    when Prism::DefNode
      instance = node.receiver.nil?
      @blocked[owner] = true if node.name == :errors
    when Prism::BlockNode, Prism::LambdaNode
      instance = false
    when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode
      @blocked[owner] = true if node.name == :@errors
    when Prism::CallNode
      p = node.receiver
      if node.name == :add && p.is_a?(Prism::CallNode) && p.name == :errors
        simple = !node.safe_navigation? && !p.safe_navigation? && !node.block && !p.block &&
                 args(p).empty? && args(node).size.between?(1, 3) &&
                 args(node).none? { _1.is_a?(Prism::SplatNode) }
        kw = args(node).last
        if kw.is_a?(Prism::KeywordHashNode)
          simple &&= kw.elements.all? do |e|
            e.is_a?(Prism::AssocNode) && e.key.is_a?(Prism::SymbolNode) && e.key.unescaped != "strict"
          end
        end
        local = !p.receiver || p.receiver.is_a?(Prism::SelfNode)
        discarded = parent.is_a?(Prism::StatementsNode) && parent.body.last != node
        @rows << [simple, instance && local ? owner : nil, discarded]
      end
    end
    node.compact_child_nodes.each { visit(_1, owner, instance, node) }
  end

  def model?(name)
    seen = []
    until name == "ActiveRecord::Base"
      return false if !name || seen.include?(name) || @blocked[name] || @parents[name].uniq.size != 1
      seen << name
      name = @parents[name].first
    end
    true
  end

  def labels
    @rows.map { |shape, name, discarded| [shape, shape && model?(name), discarded] }
  end
end

def parse_errors(survey, src)
  r = Prism.parse(src)
  raise unless r.success?
  survey.visit(r.value)
end

shop = ErrorSurvey.new
parse_errors(shop, <<~SHOP)
  class Shop < ActiveRecord::Base
    def validate
      errors.add(:label)
      other.errors.add(:label)
    end
  end
  class Changed < Shop
    def errors = nil
    def run = errors.add(:label)
  end
SHOP
raise unless shop.labels == [[true,true,true], [true,false,false], [true,false,false]]
surveys = Hash.new { |h, app| h[app] = ErrorSurvey.new }
files(ARGV.fetch(0)) do |f, src, app|
  parse_errors(surveys[app], src) if f.start_with?("app/", "lib/")
end
p surveys.values.flat_map(&:labels).tally
