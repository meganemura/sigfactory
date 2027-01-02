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
]
