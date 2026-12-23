# Run with SIGFACTORY_INTERFACES=1 and FORM=normal, custom, substitute, prepend, or inherited. DIRECT=1 also checks direct calls.
require "test_helper"
class InterfaceFactory < Minitest::Test
  def test_construction
    form = ENV.fetch("FORM","custom")
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      path = "app/models/item_factory.rb"
      source = <<~SRC
        class ItemFactory
          class Parent
            #{"def self.new(value) = allocate" if form == "inherited"}
          end
          class Entry < Parent
            #{{"prepend"=>"module Factory; def new(value) = Entry.allocate; end; singleton_class.prepend(Factory)", "custom"=>"def self.new(value) = allocate", "substitute"=>"def self.title = :ok; def self.new(value) = super(self)"}[form]}
            def initialize(value) = value.title
          end
          def build(x) = Entry.new(x)
          def invoke = build(nil)
          #{"def direct = Entry.new(nil)" if ENV["DIRECT"] == "1"}
        end
      SRC
      Probe.write(root,path,source)
      scope = Module.new
      scope.module_eval(source)
      factory = scope.const_get(:ItemFactory)
      p factory.const_get(:Entry).method(:new).owner
      calls = ENV["DIRECT"] == "1" ? [:invoke, :direct] : [:invoke]
      calls.each do |name|
        if form == "normal"
          error = assert_raises(NoMethodError) { factory.new.public_send(name) }
          assert_equal :title, error.name
          assert_nil error.receiver
        else
          assert_instance_of factory.const_get(:Entry), factory.new.public_send(name)
        end
      end
      code,msg,err = Shop.sigfactory(root,"rbs")
      assert_equal 0, code, msg+err
      text = File.read(File.join(root,"sig/sigfactory/item_factory.rbs"))
      puts text
      Dir.glob(File.join(root,"sig/sigfactory/item_factory/**/*.rbs")).each { puts File.read(_1) }
      code,msg,err = Shop.sigfactory(root,"check","--no-baseline",path)
      puts msg
      assert_includes [0,1],code,err
      if form == "normal" && ENV["SIGFACTORY_INTERFACES"] == "1"
        assert_match(/item_factory\.rb:10:/,msg)
        assert_match(/item_factory\.rb:11:/,msg) if ENV["DIRECT"] == "1"
      elsif form != "normal"
        refute_match(/def build: .*_Needs_title/, text)
        refute_match(/item_factory\.rb:(?:10|11):/,msg)
      end
    end
  end
end
