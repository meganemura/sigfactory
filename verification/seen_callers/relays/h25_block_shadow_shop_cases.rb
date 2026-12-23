SHOP = { "write" => {"app/models/k0a.rb" => "class K0a\n  def one = held_k0a(1)\n\n  private\n\n  def held_k0a(item) = @kept = item\nend\n", "app/models/ch25.rb" => "class Ch25\n  def one = held_h25(1)\n  def relay_h25(target) = [[:held, :h25].join(\"_\").to_sym].each { |target| send(target, :odd) }\n  def two = relay_h25(:size)\n  attr_reader :kept\n\n  private\n\n  def held_h25(item) = @kept = item\nend\n"} }.freeze
RUN = "Ch25.new.tap { |b| b.two }.kept"
CASES = [["h25_block_shadow", nil, ":odd", "Ch25#held_h25(item)"], ["h25_block_shadow plain", nil, "1", "K0a#held_k0a(item)"]].freeze
