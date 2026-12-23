# Run from the GivenNames checkout with bundle exec ruby -Ilib PATH.
require "sigfactory/given_names"

bad = []
["ignored=nil", "ignored=binding.local_variable_set(:side,:last)",
 "ignored: binding.local_variable_set(:side,:last)"].each_with_index do |default, i|
  source = <<~SRC
    class Page
      def self.pick(obj, side, #{default}) = obj.public_send(side)
    end
    Page.pick([:first,:last], :first)
  SRC
  actual = Module.new.module_eval(source)
  raise unless actual == (i.zero? ? :first : :last)
  text = {"page.rb" => source}
  names = Sigfactory::GivenNames.new([Prism.parse(source).value]).sent(text)
  result = names.dig("page.rb", 1)&.values&.flatten
  p [default, actual, result]
  bad << i if result && !result.include?(actual.to_s)
end
abort "Wrong call targets at #{bad.inspect}" unless bad.empty?
