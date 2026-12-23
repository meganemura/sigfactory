SHOP = { "write" => {"app/models/k0a.rb" => "class K0a\n  def one = held_k0a(1)\n\n  private\n\n  def held_k0a(item) = @kept = item\nend\n", "app/models/ck0.rb" => "class Ck0\n  def one = held_k0(1)\n  def relay_k0(target) = send(target, :odd)\n  def go = tap { relay_k0(:size) rescue 1 }\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n"} }.freeze
RUN = "Ck0.new.tap { |b| b.one }.kept"
CASES = [["k0", nil, "1", "Ck0#held_k0(item)"], ["k0 plain", nil, "1", "K0a#held_k0a(item)"]].freeze
