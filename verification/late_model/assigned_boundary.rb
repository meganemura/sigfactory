# Run with bundle exec ruby -Ilib PATH. Compare analyzer inputs for identical runtime behavior.
require "sigfactory"
files = {
  "app/models/parcel_box.rb" => "class ParcelBox; def initialize; @weight = 1; end; def weight = @weight; end",
  "app/models/factory_probe.rb" => <<~SRC
    class FactoryProbe
      def self.pick(host, side) = host.public_send(side)
      def first = FactoryProbe.pick(ParcelBox, :new)
      def read = Dispatcher.run(FactoryProbe.new, ParcelBox).weight
    end
  SRC
}
variants = {
  normal: "obj.class.pick(host, :new)",
  direct: "obj.class.pick(host, :allocate)",
  symbol: "obj.class.public_send(:pick, host, :allocate)",
  computed: "obj.class.public_send(%w[pi ck].join, host, :allocate)",
  relay: "relay(obj.class, host)",
  method: "obj.class.method(:pick).call(host, :allocate)"
}
missing = []
variants.each do |label, expr|
  helper = label == :relay ? "def self.relay(factory, host) = factory.pick(host, :allocate)" : ""
  other = {"lib/dispatcher.rb"=>"module Dispatcher\n  #{helper}\n  def self.run(obj, host) = #{expr}\nend"}
  scope = Module.new
  files.merge(other).each_value { scope.module_eval(_1) }
  value = scope.const_get(:FactoryProbe).new.read
  raise unless value == (label == :normal ? 1 : nil)
  results = [:absent, :other, :unread, :app].map do |mode|
    library = Sigfactory::Assigned::UNREAD.with(plain: false, others: mode == :other ? other : {}, unread: mode == :unread ? other.values : [])
    rows = Sigfactory::Assigned.variables(mode == :app ? files.merge(other) : files, [], library: library)
    row = rows.find { _1.owner == "::ParcelBox" } or raise "missing ivar"
    missing << [label, mode] if value.nil? && row.settled?
    [mode,row.settled?]
  end
  p [label,value,results.to_h]
end
abort "Uninitialized but settled: #{missing.inspect}" unless missing.empty?
