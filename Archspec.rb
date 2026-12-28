# frozen_string_literal: true

source "lib/**/*.rb", "lean_to_ruby/**/*.rb", "verification/semantics/derived.rb", "verification/semantics/plan_reader.rb"

shapes = %w[lib/sigfactory/data_shapes.rb lib/sigfactory/data_shapes/**/*.rb]
component :data_shapes, in: shapes
component :booted, in: "lib/sigfactory/booted/**/*.rb"
component :library, in: "lib/**/*.rb", except: shapes + ["lib/sigfactory/booted/**/*.rb"]

data_shapes.cannot_use :library, :booted
booted.cannot_reference_constants "Steep", "RBS"

component :compiler, in: "lean_to_ruby/**/*.rb"
component :generated, in: "verification/semantics/derived.rb"
component :entry, in: "verification/semantics/plan_reader.rb"

compiler.cannot_reference_constants "Sigfactory"
library.cannot_use :compiler
booted.cannot_use :compiler
data_shapes.cannot_use :compiler
generated.cannot_reference_constants "Sigfactory", "Prism", "Steep", "RBS", "LeanToRuby"
generated.can_only_be_used_by :entry
