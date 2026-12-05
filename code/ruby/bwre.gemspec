# frozen_string_literal: true

require_relative 'lib/bwre'

Gem::Specification.new do |spec|
  spec.name          = 'bwre'
  spec.version       = '1.0.0'
  spec.authors       = ['BWRE']
  spec.summary       = 'BWRE/1 self-rendered window engine (layout, hit-test, interaction)'
  spec.description   = 'Integer-only implementation of the BWRE/1 spec: deterministic layout ' \
                       'of an Adobe-style self-rendered window, pixel hit-testing and the ' \
                       'move/resize/minimize/maximize/close interaction state machine.'
  spec.homepage      = 'https://example.invalid/bwre'
  spec.license       = 'MIT'
  spec.required_ruby_version = '>= 3.0'
  spec.files         = Dir['lib/**/*.rb'] + Dir['bin/*'] + ['README.md']
  spec.bindir        = 'bin'
  spec.executables   = ['bwre']
  spec.require_paths = ['lib']
end
