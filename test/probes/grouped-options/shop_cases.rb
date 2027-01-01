# frozen_string_literal: true

reads = {
  "counted" => "count",
  "sized" => "size",
  "least" => "minimum(:coupon_id)",
  "greatest" => "maximum(:coupon_id)",
  "loaded" => "load.size"
}
methods = reads.map do |name, read|
  <<~SRC
    def #{name}
      rows = Order.all
      rows.merge!(group: :status)
      rows.#{read}
    end
  SRC
end
SHOP = { "write" => {
  "Steepfile" => "target :app do\n  signature 'sig'\n  check 'app/models/group_report.rb'\nend\n",
  "app/models/group_report.rb" => "class GroupReport\n#{methods.join}\n  def ordinary = Order.all.count\n  def unrelated = Customer.all.count\nend\n"
} }.freeze

# An empty table still gives a hash for grouped calculations. The size of
# an already loaded relation counts the array of records.
CASES = (reads.keys + %w[ordinary unrelated]).map do |name|
  [name, nil, %w[loaded ordinary unrelated].include?(name) ? "0" : "{}", "GroupReport##{name}"]
end.freeze
