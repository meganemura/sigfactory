SHOP = { "write" => {"app/models/k0a.rb" => "class K0a\n  def one = held_k0a(1)\n\n  private\n\n  def held_k0a(item) = @kept = item\nend\n", "app/models/ch18.rb" => "class Ch18\n  def one = held_h18(1)\n  def two(name = \"h18\") = method(\"held_\#{name}\").call(:odd)\n  attr_reader :kept\n\n  private\n\n  def held_h18(item) = @kept = item\nend\n"} }.freeze
RUN = "Ch18.new.tap { |b| b.two }.kept"
CASES = [["h18_part_method", nil, ":odd", "Ch18#held_h18(item)"], ["h18_part_method plain", nil, "1", "K0a#held_k0a(item)"]].freeze
