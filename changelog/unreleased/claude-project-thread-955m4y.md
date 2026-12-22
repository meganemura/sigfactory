### Fixed

- A model's own class method, such as `def self.first`, or one of `ApplicationRecord`, keeps its own type where a shipped contract types the library's method of the name.
