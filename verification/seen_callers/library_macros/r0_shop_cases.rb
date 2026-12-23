SHOP = { "write" => {"app/models/k0a.rb" => "class K0a\n  def one = held_k0a(1)\n\n  private\n\n  def held_k0a(item) = @kept = item\nend\n", "app/models/cr0.rb" => "class Cr0\n  include ActiveModel::Model, ActiveModel::Validations, ActiveSupport::Rescuable\n  attr_accessor :a\n  attr_reader :kept\n  def one = held_r0(1)\n\n  private\n\n  def held_r0(item) = @kept = item\nend\n"} }.freeze
RUN = "Cr0.new.tap(&:one).kept"
CASES = [["r0", nil, "1", "Cr0#held_r0(item)"], ["r0 plain", nil, "1", "K0a#held_k0a(item)"]].freeze
