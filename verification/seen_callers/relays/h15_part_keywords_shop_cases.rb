SHOP = { "write" => {"app/models/k0a.rb" => "class K0a\n  def one = held_k0a(1)\n\n  private\n\n  def held_k0a(item) = @kept = item\nend\n", "app/models/ch15.rb" => "class Ch15\n  def one = held_h15(1)\n  def two(name = \"h15\") = send(\"held_\#{name}\", odd: 1)\n  attr_reader :kept\n\n  private\n\n  def held_h15(item) = @kept = item\nend\n"} }.freeze
RUN = "Ch15.new.tap { |b| b.two }.kept"
CASES = [["h15_part_keywords", nil, ":odd", "Ch15#held_h15(item)"], ["h15_part_keywords plain", nil, "1", "K0a#held_k0a(item)"]].freeze
