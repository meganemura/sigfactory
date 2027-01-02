# [name, source, run-time expression, target]: the type written for the target must hold the value.
CASES = [
  [
    "OD0 unrelated Store receiver leaves Note#label String",
    "class OD0Store\n  def read = \"kept\"\nend\nclass OD0Cache\n  def self.store = @store ||= OD0Store.new\nend\nclass OD0Note\n  def read = \"tea\"\n  def label = read\nend\nclass OD0Test\n  def run\n    s = OD0Cache.store\n    s.define_singleton_method(:read) { nil }\n    s.read\n  end\nend\n",
    "OD0Note.new.label",
    "OD0Note#label"
  ],
  [
    "OD1 counterexample Cache returns Note",
    "class OD1Note\n  def read = \"tea\"\n  def label = read\nend\nclass OD1Cache\n  def self.store = @store ||= OD1Note.new\nend\nclass OD1Test\n  def run\n    s = OD1Cache.store\n    s.define_singleton_method(:read) { nil }\n    s.label\n  end\nend\n",
    "OD1Test.new.run",
    "OD1Note#label"
  ],
  [
    "OD2 subclass of Store hits Store#read",
    "class OD2Store\n  def read = \"kept\"\n  def label = read\nend\nclass OD2Sub < OD2Store\nend\nclass OD2Cache\n  def self.store = @store ||= OD2Sub.new\nend\nclass OD2Test\n  def run\n    s = OD2Cache.store\n    s.define_singleton_method(:read) { nil }\n    s.label\n  end\nend\n",
    "OD2Test.new.run",
    "OD2Store#label"
  ],
  [
    "OD3 Store < Note hits Note#label",
    "class OD3Note\n  def read = \"tea\"\n  def label = read\nend\nclass OD3Store < OD3Note\nend\nclass OD3Test\n  def run\n    s = OD3Store.new\n    s.define_singleton_method(:read) { nil }\n    s.label\n  end\nend\n",
    "OD3Test.new.run",
    "OD3Note#label"
  ],
  [
    "OD4 shared module included in Store and Note",
    "module OD4Shared\n  def read = \"mod\"\n  def label = read\nend\nclass OD4Store\n  include OD4Shared\nend\nclass OD4Note\n  include OD4Shared\nend\nclass OD4Test\n  def run\n    s = OD4Store.new\n    s.define_singleton_method(:read) { nil }\n    s.label\n  end\nend\n",
    "OD4Test.new.run",
    "OD4Shared#label"
  ],
  [
    "OD5 same-line literal and send definer",
    "class OD5Store\n  def other = 1\nend\nclass OD5Note\n  def read = \"ok\"\nend\ns5 = OD5Store.new\nn5 = OD5Note.new\ns5.define_singleton_method(:other) { 2 }; n5.send(:define_singleton_method, :read) { nil }\n",
    "n5.read",
    "OD5Note#read"
  ],
  [
    "OD6 constant reassignment Store = Note",
    "class OD6Note\n  def read = \"note\"\nend\nclass OD6Store\n  def read = \"store\"\nend\nOD6Store = OD6Note\ns6 = OD6Store.new\ns6.define_singleton_method(:read) { nil }\n",
    "s6.read",
    "OD6Note#read"
  ],
  [
    "OD7 eval catch-all beside narrowed definer",
    "class OD7Store\n  def read = \"store\"\nend\nclass OD7Note\n  def read = \"note\"\n  def label = read\nend\ns7 = OD7Store.new\ns7.define_singleton_method(:read) { nil }\neval(\"class OD7Note; def read = 42; end\")\n",
    "OD7Note.new.label",
    "OD7Note#label"
  ],
  [
    "OD8 receiver typed Store | Note",
    "class OD8Store\n  def read = \"store\"\nend\nclass OD8Note\n  def read = \"note\"\n  def label = read\nend\nclass OD8Test\n  def run(flag)\n    s = flag ? OD8Store.new : OD8Note.new\n    s.define_singleton_method(:read) { nil }\n    s\n  end\nend\n",
    "OD8Test.new.run(false).label",
    "OD8Note#label"
  ],
  [
    "OD9 singleton class receiver on class object",
    "class OD9Store\n  def self.read = \"store\"\nend\nclass OD9Sub < OD9Store\nend\nOD9Sub.define_singleton_method(:read) { nil }\n",
    "OD9Sub.read",
    "OD9Store.read"
  ],
  [
    "OD10 CacheTest#test_miss stays untyped on Store#read",
    "class OD10Store\n  def read = \"kept\"\nend\nclass OD10Note\n  def read = \"tea\"\n  def label = read\nend\nclass OD10Test\n  def run\n    s = OD10Store.new\n    s.define_singleton_method(:read) { nil }\n    s.read\n  end\nend\n",
    "OD10Test.new.run",
    "OD10Test#run"
  ],
  [
    "OD11 Class.new(Store) subclass",
    "class OD11Store\n  def read = \"kept\"\n  def label = read\nend\nod11_sub = Class.new(OD11Store)\nod11_obj = od11_sub.new\nod11_obj.define_singleton_method(:read) { nil }\n",
    "od11_obj.label",
    "OD11Store#label"
  ],
  [
    "OD12 aliased define_singleton_method",
    "class OD12Store\n  def read = \"kept\"\nend\nclass OD12Note\n  def read = \"tea\"\nend\nclass Object\n  alias od12_dsm define_singleton_method\nend\nn12 = OD12Note.new\nn12.od12_dsm(:read) { nil }\n",
    "n12.read",
    "OD12Note#read"
  ],
  [
    "OD13 extend object on Note",
    "module OD13Mod\n  def read = nil\nend\nclass OD13Note\n  def read = \"tea\"\n  def label = read\nend\nn13 = OD13Note.new\nn13.extend(OD13Mod)\n",
    "n13.label",
    "OD13Note#label"
  ],
  [
    "OD14 Struct.new superclass",
    "class OD14Base\n  def read = \"base\"\n  def label = read\nend\nclass OD14Sub < Struct.new(:x)\n  def read = \"sub\"\nend\ns14 = OD14Sub.new(1)\ns14.define_singleton_method(:read) { nil }\n",
    "s14.read",
    "OD14Sub#read"
  ],
  [
    "OD15 instance_exec block rebinds self",
    "class OD15Note\n  def read = \"a\"\n  def label = read\n  def self.one = @one ||= new\nend\nclass OD15Store\n  def read = \"b\"\nend\nclass OD15Box\n  def store = OD15Note.one\n  def on(&block) = instance_exec(&block)\nend\nclass OD15Shop\n  def store = OD15Store.new\n  def run = OD15Box.new.on { store.define_singleton_method(:read) { nil } }\nend\nOD15Shop.new.run\n",
    "OD15Note.one.label",
    "OD15Note#label"
  ],
  [
    "OD16 define_method block rebinds self",
    "class OD16Note\n  def read = \"a\"\n  def label = read\n  def self.one = @one ||= new\nend\nclass OD16Store\n  def read = \"b\"\nend\nclass OD16Box\n  def store = OD16Note.one\n  def on(&block)\n    self.class.define_method(:go, &block)\n    go\n  end\nend\nclass OD16Shop\n  def store = OD16Store.new\n  def run = OD16Box.new.on { store.define_singleton_method(:read) { nil } }\nend\nOD16Shop.new.run\n",
    "OD16Note.one.label",
    "OD16Note#label"
  ],
  [
    "OD17 Store.define_singleton_method(:new) replaced",
    "class OD17Note\n  def read = \"a\"\n  def label = read\n  def self.one = @one ||= new\nend\nclass OD17Store\n  def read = \"b\"\nend\nOD17Store.define_singleton_method(:new) { OD17Note.one }\nOD17Store.new.define_singleton_method(:read) { nil }\n",
    "OD17Note.one.label",
    "OD17Note#label"
  ],
  [
    "OD18 binding.local_variable_set rewrites receiver",
    "class OD18Note\n  def read = \"a\"\n  def label = read\n  def self.one = @one ||= new\nend\nclass OD18Store\n  def read = \"b\"\nend\nclass OD18Shop\n  def run\n    store = OD18Store.new\n    binding.local_variable_set(:store, OD18Note.one)\n    store.define_singleton_method(:read) { nil }\n  end\nend\nOD18Shop.new.run\n",
    "OD18Note.one.label",
    "OD18Note#label"
  ],
  [
    "OD19 lying is_a? narrows receiver",
    "class OD19Note\n  def read = \"a\"\n  def label = read\n  def is_a?(klass) = true\n  def self.one = @one ||= new\nend\nclass OD19Store\n  def read = \"b\"\nend\nclass OD19Shop\n  def run(any)\n    any.is_a?(OD19Store) ? any.define_singleton_method(:read) { nil } : nil\n  end\nend\nOD19Shop.new.run(OD19Note.one)\n",
    "OD19Note.one.label",
    "OD19Note#label"
  ],
  [
    "OD20 replaced array element receiver",
    "class OD20Note\n  def read = \"a\"\n  def label = read\n  def self.one = @one ||= new\nend\nclass OD20Store\n  def read = \"b\"\nend\nclass OD20Shop\n  def fill(all) = all.replace([OD20Note.one])\n  def run\n    stores = [OD20Store.new]\n    fill(stores)\n    stores.each { |s| s.define_singleton_method(:read) { nil } }\n  end\nend\nOD20Shop.new.run\n",
    "OD20Note.one.label",
    "OD20Note#label"
  ],
]
