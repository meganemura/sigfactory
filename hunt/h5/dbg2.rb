$:.unshift "#{ENV.fetch("CHECKOUT")}/lib"
require "sigfactory/cli"
w = Sigfactory::Guarded::Walk
w.prepend(Module.new {
  %i[guards? writes? action? callback? wrapped? answered? ends_guarded? same_again?].each { |m| define_method(m) { |*a, **k| r = k.empty? ? super(*a) : super(*a, **k); STDERR.puts "DBG #{m} #{a.map { _1.respond_to?(:name) && !_1.is_a?(Symbol) ? _1.name : _1.to_s[0,40] }} #{k} => #{r.inspect}" if @name == :@order; r } } })
load "#{ENV.fetch("CHECKOUT")}/exe/sigfactory"
