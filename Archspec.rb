# frozen_string_literal: true

source "lib/**/*.rb"

shapes = %w[lib/sigfactory/data_shapes.rb lib/sigfactory/data_shapes/**/*.rb]
component :data_shapes, in: shapes
component :booted, in: "lib/sigfactory/booted/**/*.rb"
component :library, in: "lib/**/*.rb", except: shapes + ["lib/sigfactory/booted/**/*.rb"]

data_shapes.cannot_use :library, :booted
booted.cannot_reference_constants "Steep", "RBS"
