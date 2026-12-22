# From the checkout under test, bundle exec ruby PATH.
# Compare two representations of the same three synthetic slots.
require "./verification/targets/declaration_coverage"
require "./verification/targets/slots"
inventory = DeclarationCoverage.new("app/item.rb" => "class Item\n  def read(x) = @x = x\nend\n")
failures = []
{"String"=>[3,0], "untyped"=>[0,0], "_Needs_title"=>[0,3], ":_Needs_title"=>[3,0]}.each do |type, expected|
  text = <<~RBS
    interface _Needs_title
      def title: (?) -> untyped
    end
    class Item
      @x: #{type}
      def read: (#{type}) -> #{type}
    end
  RBS
  row = {"owner"=>"Item", "type"=>type}
  entries = Slots.slots("methods"=>[row.merge("name"=>"read")],
                        "parameters"=>[row.merge("method"=>"read", "parameter"=>"x")],
                        "variables"=>[row.merge("name"=>"@x")])
  results = [entries.count(&:typed), entries.count(&:interface)]
  rbs = inventory.measure([text]).fetch(:total)
  raise unless entries.size == 3 && rbs.fetch(:total) == 3
  files = rbs.values_at(:typed, :interface)
  p type: type, expected: expected, results: results, signatures: files
  failures << type unless results == expected && files == expected
end
abort "Misclassified: #{failures.inspect}" unless failures.empty?
