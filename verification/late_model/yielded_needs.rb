# bundle exec ruby -Ilib PATH from the checkout under test.
# The resolver provides the exact targets for the calls passing x.
# A false map value still represents a need, just not the first send.
require "sigfactory/needs"
source = <<~'SRC'
  class Around
    def before(x)
      yield
      x.title
    end
    def after(x)
      x.title
      yield
    end
    def escape(x) = before(x) { break :ok }
    def resume(x) = before(x) { next :ok }
    def too_late(x) = after(x) { break :ok }
    def returns(x) = before(x) { return :ok }
    def forwarded(x, &block) = before(x, &block)
    def nested(x) = forwarded(x) { break :ok }
    def replaced(x)
      before(x) { raise ArgumentError }
    rescue ArgumentError
      :ok
    end
  end
SRC
eval(source)
resolver = ->(_, call) { %i[before after forwarded].include?(call.name) ? ["::Around##{call.name}"] : [] }
analysis = Sigfactory::Needs.new({"around.rb" => source}, resolver)
obj = Around.new
wrong = []
%i[escape resume too_late returns nested replaced].each do |name|
  needs = analysis.of("::Around##{name}", 0).fetch(:value)
  asked = begin
    raise "unexpected result" unless obj.public_send(name, 7) == :ok
    false
  rescue NoMethodError => e
    raise unless e.receiver == 7 && e.name == :title
    true
  end
  p [name, asked, needs]
  wrong << name if !asked && needs.key?("title")
end
abort "Unsound requirements: #{wrong.inspect}" unless wrong.empty?
