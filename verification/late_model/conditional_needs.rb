require "sigfactory/needs"
source = <<~'SRC'
  class GuardedReads
    @@memo = true
    def initialize = @saved = true
    def safe(x, target) = target&.push(x.title)
    def memo(x, old) = old ||= x.title
    def both(x, old) = old &&= x.title
    def eager(x) = x.title
    def ivar(x) = @saved ||= x.title
    def cold(x) = @empty &&= x.title
    def shared(x) = @@memo ||= x.title
    def global(x) = $stdout ||= x.title
  end
SRC
eval(source)
analysis = Sigfactory::Needs.new({"guard.rb"=>source}, ->(*_){[]})
obj = GuardedReads.new
errors = []
GuardedReads.instance_methods(false).each do |name|
  args = {safe: [nil], memo: [true], both: [false]}.fetch(name,[])
  result = begin
    obj.public_send(name,7,*args)
    :ok
  rescue NoMethodError => e
    raise unless e.receiver == 7 && e.name == :title
    :raised
  end
  need = analysis.of("::GuardedReads##{name}",0).fetch(:value)
  p [name, result, need]
  errors << name if need.key?("title") != (result == :raised)
end
abort "Unexpected needs: #{errors.sort.inspect}" unless errors.empty?
