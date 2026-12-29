# frozen_string_literal: true

require_relative "reach"

class JoinRows
  def initialize
    @parents = Hash.new { |h, k| h[k] = [] }
    @sites = []
  end

  def read(src)
    parsed = Prism.parse(src)
    raise unless parsed.success?
    walk(parsed.value) do |n|
      if n.is_a?(Prism::ClassNode) && n.superclass
        @parents[n.constant_path.slice] << n.superclass.slice
      end
    end
    chains(src) { |pair, p, s| @sites << [p, s] if pair == %i[joins where] }
  end

  def model?(node)
    return false unless node.is_a?(Prism::ConstantReadNode)
    name = node.slice
    path = []
    until name == "ActiveRecord::Base"
      return false if path.include?(name) || @parents[name].uniq.size != 1
      path << name
      name = @parents[name].first
    end
    true
  end

  def labels
    @sites.map do |p, s|
      next :outside if args(s).empty? || args(p).empty? || p.block || s.block ||
                       p.safe_navigation? || s.safe_navigation?
      next :unknown unless model?(p.receiver) && args(p).all? { _1.is_a?(Prism::SymbolNode) }
      :conditional
    end
  end
end

shop = JoinRows.new
shop.read(<<~SHOP)
  class Shop < ActiveRecord::Base; end
  Shop.joins(:orders).where(active: true)
  Shop.joins(:orders).where.not(active: false)
  other.joins(:orders).where(active: true)
  Shop.joins("raw").where(active: true)
SHOP
raise unless shop.labels == %i[conditional outside unknown unknown]
apps = Hash.new { |h, name| h[name] = JoinRows.new }
files(ARGV.fetch(0)) { |f, s, app| apps[app].read(s) if f.start_with?("app/", "lib/") }
p apps.values.flat_map(&:labels).tally
