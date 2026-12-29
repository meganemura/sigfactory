# frozen_string_literal: true

require_relative "reach"

class RequestSites
  def initialize
    @parents = Hash.new { |h, k| h[k] = [] }
    @overrides = {}
    @sites = []
  end

  def visit(n, owner = nil, instance = false)
    case n
    when Prism::ClassNode
      owner = n.constant_path.slice
      @parents[owner] << n.superclass.slice if n.superclass
      instance = false
    when Prism::ModuleNode, Prism::SingletonClassNode
      owner = nil
      instance = false
    when Prism::DefNode
      instance = !n.receiver
      @overrides[owner] = true if n.name == :params
    when Prism::BlockNode, Prism::LambdaNode
      instance = false
    when Prism::CallNode
      p = n.receiver
      if n.name == :require && p.is_a?(Prism::CallNode) && p.name == :params
        single = !p.receiver && !p.block && args(p).empty? && !n.safe_navigation? &&
                 !n.block && args(n).one? && args(n).first.is_a?(Prism::SymbolNode)
        @sites << [single, instance ? owner : nil]
      end
    end
    n.compact_child_nodes.each { visit(_1, owner, instance) }
  end

  def controller?(owner)
    path = []
    until %w[ActionController::Base ActionController::API].include?(owner)
      return false if !owner || @overrides[owner] || path.include?(owner) || @parents[owner].uniq.size != 1
      path << owner
      owner = @parents[owner].first
    end
    true
  end

  def labels
    @sites.map { |single, owner| !single ? :outside : (controller?(owner) ? :conditional : :unknown) }
  end

  def read(src)
    result = Prism.parse(src)
    raise unless result.success?
    visit(result.value)
  end
end

shop = RequestSites.new
shop.read(<<~SHOP)
  class Shop < ActionController::Base
    def order
      params.require(:tea)
      params.require([:tea])
    end
  end
  class Other < Shop
    def params = {}
    def order = params.require(:tea)
  end
SHOP
raise unless shop.labels == %i[conditional outside unknown]
apps = Hash.new { |h, app| h[app] = RequestSites.new }
files(ARGV.fetch(0)) { |f, s, app| apps[app].read(s) if f.start_with?("app/", "lib/") }
p apps.values.flat_map(&:labels).tally
