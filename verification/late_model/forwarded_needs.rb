# bundle exec ruby -Ilib PATH on a checkout providing Sigfactory::Needs.
# The resolver is exact for the three private-to-this-example helper names.
require "sigfactory/needs"

source = <<~'SRC'
  class ForwardedReads
    def title = :ok
    def post(item = self, last) = item.title
    def keyword(item:) = item.title
    def pair(item, other) = item.title

    def omitted(x) = post(x)
    def supplied(x) = post(x, self)
    def options = {item: self}
    def overwritten(x) = keyword(item: x, **options)
    def final(x) = keyword(**options, item: x)
    def rebound(x)
      saved = self
      pair(saved, saved = x)
    end
    def captured(x)
      saved = x
      pair(saved, saved = self)
    end
  end
SRC
eval(source)
resolver = ->(_, call) { %i[post keyword pair].include?(call.name) ? ["::ForwardedReads##{call.name}"] : [] }
analysis = Sigfactory::Needs.new({"forwarded.rb" => source}, resolver)
obj = ForwardedReads.new
wrong = []
%i[omitted supplied overwritten final rebound captured].each do |name|
  needs = analysis.of("::ForwardedReads##{name}", 0).fetch(:value)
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
