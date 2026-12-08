"""Generate the pack JSON Schema files. Edit here, then run:

  python tools/wpfidelity/schema/generate.py

The generated *.schema.json files are checked in; a unit test fails if they
drift from this script.
"""
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
DRAFT = 'https://json-schema.org/draft/2020-12/schema'
ID = '^[a-z0-9_]+(\\.[a-z0-9_]+)*$'
PART = '^[a-z0-9_]+$'
SLUG = '^[a-z0-9][a-z0-9_-]{0,63}$'
HEX = '^[0-9a-f]{64}$'
COLOR = '^#[0-9A-F]{8}$'
NUM = {'type': 'number'}
NONNEG = {'type': 'number', 'minimum': 0}
RECT = {'type': 'array', 'items': NUM, 'minItems': 4, 'maxItems': 4,
        'description': '[x, y, width, height] in logical px, page coordinates'}
MOTION_PROPS = ['translate_x', 'translate_y', 'scale_x', 'scale_y', 'rotate', 'opacity',
                'x', 'y', 'width', 'height', 'color']
CHECKS = ['bounds', 'opacity', 'fill', 'background', 'border', 'text', 'transform']


def obj(required, properties, **extra):
    return {'type': 'object', 'additionalProperties': False, 'required': required, 'properties': properties, **extra}


def schema(name, title, body):
    return {'$schema': DRAFT, '$id': f'{name}.schema.json', 'title': title, **body}


PROVENANCE = obj(['source', 'template', 'element', 'attribute'], {
    'source': {'type': 'string', 'description': 'id from spec.sources'},
    'template': {'type': 'string'},
    'element': {'type': ['string', 'null']},
    'attribute': {'type': 'string'},
    'resolved_from': {'type': ['string', 'null'], 'description': 'StaticResource key the value came through'},
})

SCHEMAS = {
    'pack': schema('pack', 'pack.json: identity, provenance and file hashes of one scenario pack', obj(
        ['schema_version', 'kind', 'component', 'scenario', 'viewport', 'theme', 'accent', 'clock', 'producer', 'files'], {
            'schema_version': {'const': 1},
            'kind': {'enum': ['reference', 'candidate']},
            'component': {'type': 'string', 'pattern': SLUG},
            'scenario': {'type': 'string', 'pattern': SLUG},
            'viewport': obj(['width', 'height', 'device_pixel_ratio'],
                            {'width': NONNEG, 'height': NONNEG, 'device_pixel_ratio': NONNEG}),
            'theme': {'enum': ['dark', 'light']},
            'accent': {'type': 'string', 'pattern': COLOR},
            'clock': obj(['origin'], {
                'origin': {'enum': ['first_touch_down', 'scene_start', 'injection', 'pixel_onset'],
                           'description': 'first_touch_down: t=0 is the first pointer down; scene_start for scenarios '
                                          'with no input; tracked references only: injection (host input injection '
                                          'time) or pixel_onset (first captured frame where motion is detected)'},
                'note': {'type': 'string'}}),
            'producer': obj(['tool', 'tool_version'], {
                'tool': {'type': 'string'}, 'tool_version': {'type': 'string'},
                'method': {'enum': ['probe', 'tracked'],
                           'description': 'reference only. probe (default when absent): read in-app by a native probe; '
                                          'tracked: tree and motion measured from captured frames'},
                'platform': {'type': 'string'}, 'os': {'type': 'string'}, 'toolkit': {'type': 'string'},
                'fixture': {'type': 'string'}, 'fixture_source_sha256': {'type': 'string', 'pattern': HEX},
                'xap_sha256': {'type': 'string', 'pattern': HEX}, 'probe_version': {'type': 'integer'},
                'target': {'enum': ['tester', 'chrome']}, 'flutter': {'type': 'string'},
                'renderer': {'type': ['string', 'null']}, 'chrome': {'type': ['string', 'null']},
                'font': {'enum': ['segoe-wp', 'selawik-fallback', 'native']}},
                description='Reference: platform, os, toolkit, fixture, hashes, probe_version (method tracked: platform; '
                            'fixture optional; no probe_version). Candidate: target, flutter, renderer, chrome, font.'),
            'truncated': {'type': 'boolean', 'description': 'the probe hit its row cap; motion is incomplete'},
            'spec_sha256': {'type': ['string', 'null'], 'pattern': HEX,
                            'description': 'hash of the component spec.json in force when the pack was made'},
            'files': {'type': 'object', 'required': ['tree.json', 'motion.jsonl', 'inputs.jsonl'],
                      'additionalProperties': {'type': 'string', 'pattern': HEX},
                      'description': 'relative path -> sha256 for every other file in the pack'},
        })),
    'tree': schema('tree', 'tree.json: mapped nodes at rest, before the first input', {
        **obj(['schema_version', 'nodes'], {
            'schema_version': {'const': 1},
            'nodes': {'type': 'array', 'items': {'$ref': '#/$defs/node'}},
            'unmapped': {'type': 'array', 'description': 'named elements absent from map.json (diagnostic)',
                         'items': {'type': 'object', 'required': ['native'],
                                   'properties': {'native': {'type': 'string'}, 'type': {'type': 'string'}, 'bounds': RECT}}},
        }),
        '$defs': {'node': obj(['id', 'type', 'bounds', 'opacity'], {
            'id': {'type': 'string', 'pattern': ID, 'description': '<instance>.<part> from map.json'},
            'native': {'type': 'string', 'description': 'native element path, for example Wifi/SwitchThumb'},
            'flutter': {'type': 'string', 'description': 'how the candidate found it, for example key:wp-toggle-track'},
            'type': {'type': 'string'},
            'bounds': RECT,
            'opacity': {'type': 'number', 'minimum': 0, 'maximum': 1, 'description': 'effective, including ancestors'},
            'visible': {'type': 'boolean'},
            'transform': obj([], {k: NUM for k in ('translate_x', 'translate_y', 'scale_x', 'scale_y', 'rotate')}),
            'fill': {'type': ['string', 'null'], 'pattern': COLOR},
            'background': {'type': ['string', 'null'], 'pattern': COLOR},
            'border': obj(['color', 'widths'], {
                'color': {'type': 'string', 'pattern': COLOR},
                'widths': {'type': 'array', 'items': NONNEG, 'minItems': 4, 'maxItems': 4,
                           'description': '[left, top, right, bottom]'}}),
            'text': obj(['content', 'font_family', 'font_size', 'font_weight', 'foreground'], {
                'content': {'type': 'string'}, 'font_family': {'type': 'string'}, 'font_size': NONNEG,
                'font_weight': {'type': 'integer', 'minimum': 100, 'maximum': 1000},
                'foreground': {'type': 'string', 'pattern': COLOR},
                'baseline': {'type': ['number', 'null'], 'description': 'first baseline, page y'},
                'line_bounds': RECT}),
        })},
    }),
    'motion-row': schema('motion-row', 'one line of motion.jsonl: a sampled value', obj(
        ['t_ms', 'node', 'property', 'value', 'source'], {
            't_ms': {'type': 'number', 'description': 'ms relative to the clock origin'},
            'node': {'type': 'string', 'pattern': ID},
            'property': {'enum': MOTION_PROPS},
            'value': {'type': ['number', 'string'], 'description': 'number, or #AARRGGBB for color'},
            'source': {'enum': ['measured', 'seeked', 'analytic', 'sampled', 'tracked'],
                       'description': 'measured: native per-frame read; seeked: native paused storyboard; '
                                      'analytic: reconstructed from spec; sampled: Flutter value at this t_ms; '
                                      'tracked: measured from captured frames'},
            'uncertainty_ms': {**NONNEG, 'description': 'tracked rows only (required there): the sample time is '
                                                        't_ms +/- this, at most the capture interval at the sample'},
            'uncertainty': {**NONNEG, 'description': 'tracked rows only (required there): the value is value +/- this, '
                                                     'in the unit of the row property (px, degrees, scale or opacity)'},
        })),
    'input-row': schema('input-row', 'one line of inputs.jsonl: a pointer event', obj(
        ['t_ms', 'event', 'pointer', 'x', 'y'], {
            't_ms': NUM, 'event': {'enum': ['down', 'move', 'up', 'cancel']},
            'pointer': {'type': 'integer', 'minimum': 0}, 'x': NUM, 'y': NUM})),
    'frames': schema('frames', 'frames.json: stills and their times', obj(['schema_version', 'frames'], {
        'schema_version': {'const': 1},
        'bundle': {'type': ['string', 'null'], 'description': 'release asset holding frames/ when not on disk'},
        'frames': {'type': 'array', 'items': obj(['file', 't_ms', 'sha256', 'width', 'height'], {
            'file': {'type': 'string', 'pattern': '^frames/[A-Za-z0-9_.-]+\\.png$'}, 't_ms': NUM,
            'sha256': {'type': 'string', 'pattern': HEX}, 'width': {'type': 'integer'}, 'height': {'type': 'integer'},
            'kind': {'enum': ['rest', 'seeked', 'screenshot', 'rendered']}})},
    })),
    'spec': schema('spec', 'spec.json: expected values read from SDK and Toolkit source, per component', obj(
        ['schema_version', 'component', 'sources', 'values', 'storyboards'], {
            'schema_version': {'const': 1},
            'component': {'type': 'string', 'pattern': SLUG},
            'theme': {'enum': ['dark', 'light']},
            'sources': {'type': 'array', 'items': obj(['id', 'file', 'sha256'], {
                'id': {'type': 'string'}, 'file': {'type': 'string'}, 'package': {'type': 'string'},
                'sha256': {'type': 'string', 'pattern': HEX}, 'license': {'type': 'string'}})},
            'values': {'type': 'array', 'items': obj(['part', 'property', 'value', 'unit', 'provenance'], {
                'part': {'type': 'string', 'pattern': PART}, 'property': {'type': 'string'}, 'value': {},
                'unit': {'enum': ['px', 'color', 'opacity', 'weight', 'ms', 'thickness', 'family', 'none']},
                'provenance': PROVENANCE})},
            'storyboards': {'type': 'array', 'items': obj(['id', 'kind', 'duration_ms', 'easing', 'targets', 'provenance'], {
                'id': {'type': 'string'},
                'kind': {'enum': ['generated_transition', 'state', 'transition_storyboard', 'storyboard']},
                'group': {'type': ['string', 'null']}, 'from': {'type': ['string', 'null']}, 'to': {'type': ['string', 'null']},
                'duration_ms': NONNEG, 'begin_ms': NONNEG,
                'easing': {'type': ['object', 'null'], 'description': '{type, mode, ...parameters}; null means linear'},
                'targets': {'type': 'array', 'items': {'type': 'object', 'required': ['part', 'property'],
                                                       'properties': {'part': {'type': 'string'}, 'property': {'type': 'string'},
                                                                      'from': {}, 'to': {}}}},
                'provenance': PROVENANCE,
                'note': {'type': 'string'}})},
            'unresolved': {'type': 'array', 'description': 'attributes whose value could not be resolved, with the reason'},
        })),
    'map': schema('map', 'components/<component>/map.json: node ids shared by native and Flutter', obj(
        ['schema_version', 'component', 'instances', 'parts'], {
            'schema_version': {'const': 1},
            'component': {'type': 'string', 'pattern': SLUG},
            'instances': {'type': 'object', 'propertyNames': {'pattern': PART},
                          'description': 'node id prefix -> native x:Name in the fixture and Flutter ValueKey in the scene',
                          'additionalProperties': obj(['native', 'flutter'], {
                              'native': {'type': 'string'}, 'flutter': {'type': 'string'},
                              'state': {'type': 'string',
                                        'description': 'visual state the fixture holds this instance in (for example '
                                                       'Disabled); spec checks use that state storyboard\'s values'}})},
            'parts': {'type': 'object', 'propertyNames': {'pattern': PART},
                      'description': 'part name -> how to find it on each side',
                      'additionalProperties': obj(['native', 'flutter', 'checks'], {
                          'native': {'type': 'string', 'description': 'x:Name inside the template, or "." for the instance root'},
                          'flutter': {'type': 'string', 'pattern': '^(key|adapter|root):[A-Za-z0-9_.-]*$',
                                      'description': 'key:<ValueKey>, adapter:<name> for painted geometry, or root:'},
                          'checks': {'type': 'array', 'items': {'enum': CHECKS}},
                          'motion': {'type': 'array', 'items': {'enum': MOTION_PROPS}},
                          'note': {'type': 'string'}})},
        })),
}


def render(name):
    return json.dumps(SCHEMAS[name], indent=2) + '\n'


if __name__ == '__main__':
    for name in SCHEMAS:
        (HERE / f'{name}.schema.json').write_text(render(name), encoding='utf-8', newline='\n')
    print(', '.join(SCHEMAS))
