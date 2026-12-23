SHOP = { "write" => {"app/models/k0a.rb" => "class K0a\n  def one = held_k0a(1)\n\n  private\n\n  def held_k0a(item) = @kept = item\nend\n", "app/models/ch23.rb" => "class Ch23\n  def one = held_h23(1)\n  def two(name = \"h23\") = send(%(held_\#{name}).to_sym, :odd)\n  attr_reader :kept\n\n  private\n\n  def held_h23(item) = @kept = item\nend\n"} }.freeze
RUN = "Ch23.new.tap { |b| b.two }.kept"
CASES = [["h23_part_percent", nil, ":odd", "Ch23#held_h23(item)"], ["h23_part_percent plain", nil, "1", "K0a#held_k0a(item)"]].freeze
