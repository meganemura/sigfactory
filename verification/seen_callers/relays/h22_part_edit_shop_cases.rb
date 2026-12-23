SHOP = { "write" => {"app/models/k0a.rb" => "class K0a\n  def one = held_k0a(1)\n\n  private\n\n  def held_k0a(item) = @kept = item\nend\n", "app/models/ch22.rb" => "class Ch22\n  def one = held_h22(1)\n  def two(name = \"h22\") = send(\"xx_held_\#{name}\".delete_prefix(\"xx_\"), :odd)\n  attr_reader :kept\n\n  private\n\n  def held_h22(item) = @kept = item\nend\n"} }.freeze
RUN = "Ch22.new.tap { |b| b.two }.kept"
CASES = [["h22_part_edit", nil, ":odd", "Ch22#held_h22(item)"], ["h22_part_edit plain", nil, "1", "K0a#held_k0a(item)"]].freeze
