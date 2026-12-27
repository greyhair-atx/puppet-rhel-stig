type Stigs::FeatureState = Variant[
  Struct[{
    'state'       => Enum['available'],
    'required_by' => Array[String[1]],
  }],
  Struct[{
    'state'       => Enum['absent', 'masked', 'stopped'],
    'required_by' => Array[String[1], 0, 0],
  }],
]
