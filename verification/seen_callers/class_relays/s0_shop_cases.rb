SHOP = { "write" => {"app/models/k0a.rb" => "class K0a\n  def one = held_k0a(1)\n\n  private\n\n  def held_k0a(item) = @kept = item\nend\n", "app/models/cs0.rb" => "class Cs0\n  def self.pick_s0(name) = new.tap { |b| b.send(name, :odd) }\n  def self.go = (pick_s0(:size) rescue 1)\n  attr_reader :kept\n  def one(*) = held_s0(1)\n  \n\n  private\n\n  def held_s0(item) = @kept = item\nend\n"} }.freeze
RUN = "(Cs0.new.tap(&:one)).kept"
CASES = [["s0", nil, "1", "Cs0#held_s0(item)"], ["s0 plain", nil, "1", "K0a#held_k0a(item)"]].freeze
