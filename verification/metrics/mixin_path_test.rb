# frozen_string_literal: true

require_relative "mixin_path"
require_relative "../lean/selector_replay"

index = MixinPath.new
index.add("module A; module M; end; end")
index.add("module B; module A; end; include A::M; include ::A::M; end")
raise unless index.counts == { child_missing: 1, module_candidate: 1 }

index.add("module A::M; end")
raise unless index.counts == { child_missing: 1, multiple: 1 }

root = Module.new
root.module_eval("module A; module M; end; end; module B; AliasName = A; end")
original = root.const_get(:A, false)
root.send(:remove_const, :A)
root.const_set(:A, Module.new)
raise unless root.module_eval("B::AliasName::M").equal?(original.const_get(:M, false))

SelectorReplay.verify([<<~LEAN])
  import MixinPath
  open Sigfactory.MixinPath Sigfactory.MixinAlias
  def env : Env
    | "A" => some "outer"
    | "outer::M" => some "original"
    | "B::AliasName" => some "outer"
    | _ => none
  def shadow := Sigfactory.MixinAlias.set env "B::A" (some "inner")
  #guard resolve env ["B::A","A"] ["M"] == some "original"
  #guard resolve shadow ["B::A","A"] ["M"] == none
  #guard resolve shadow ["A"] ["M"] == some "original"
  #guard reads shadow "inner" ["M","N"] == ["inner::M"]
  #guard resolve (Sigfactory.MixinAlias.set env "A" (some "new")) ["B::AliasName"] ["M"] == some "original"
LEAN
puts "Two index checks, Ruby alias and five Lean controls passed"
