src = File.read(File.join(__dir__, "check.rb")); eval(src[/\A.*?(?=^DESK)/m])
Dir.mktmpdir do |dir|
  Shop.copy(dir, database: true)
  config = File.join(dir, "config/sigfactory.rb"); File.write(config, "#{File.read(config)}\nSigfactory.infer_types = true\n")
  order = File.join(dir, "app/models/order.rb"); File.write(order, File.read(order).sub(/^  belongs_to :customer\n/, "\\0  delegate :badge, :plainb, to: :customer\n"))
  c = File.join(dir, "app/models/customer.rb"); File.write(c, "#{File.read(c)}\nclass Customer\n  def badge(size) = size.to_s\n  def plainb(size) = size.to_s\n  after_find { define_singleton_method(:badge) { |*s| s.join } }\nend\n")
  File.write(File.join(dir,"app/models/usesb.rb"), "class Usesb\n  def self.go = Order.first!.badge(1, 2)\nend\n")
  puts Shop.sigfactory(dir, "rbs")[2].to_s[0, 300]
  puts File.read(File.join(dir, "sig/sigfactory/order.rbs")).lines.grep(/def (badge|plainb)/)
  puts Shop.sigfactory(dir, "check")[1].lines.grep(/usesb/)
end
