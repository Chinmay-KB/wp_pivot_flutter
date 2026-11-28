"""A small JSON Schema (2020-12 subset) validator, standard library only.

Supports exactly the keywords used by tools/wpfidelity/schema/*.schema.json:
$ref (local), type, const, enum, pattern, minimum, maximum, minItems,
maxItems, items, properties, required, additionalProperties, propertyNames.
Unknown keywords that affect validation raise, so the schemas cannot silently
outgrow the validator.
"""
from __future__ import annotations

import json
import re
from functools import lru_cache
from pathlib import Path

SCHEMA_DIR = Path(__file__).resolve().parents[1] / 'schema'

ANNOTATIONS = {'$schema', '$id', 'title', 'description', '$defs'}
SUPPORTED = ANNOTATIONS | {'$ref', 'type', 'const', 'enum', 'pattern', 'minimum', 'maximum', 'minItems', 'maxItems',
                           'items', 'properties', 'required', 'additionalProperties', 'propertyNames'}


@lru_cache(maxsize=None)
def load(name: str) -> dict:
    return json.loads((SCHEMA_DIR / f'{name}.schema.json').read_text(encoding='utf-8'))


def _type_ok(value, expected: str) -> bool:
    if expected == 'null':
        return value is None
    if expected == 'boolean':
        return isinstance(value, bool)
    if expected == 'integer':
        return isinstance(value, int) and not isinstance(value, bool)
    if expected == 'number':
        return isinstance(value, (int, float)) and not isinstance(value, bool)
    if expected == 'string':
        return isinstance(value, str)
    if expected == 'array':
        return isinstance(value, list)
    if expected == 'object':
        return isinstance(value, dict)
    raise ValueError(f'unsupported type {expected}')


def _resolve(root: dict, ref: str) -> dict:
    if not ref.startswith('#/'):
        raise ValueError(f'only local $ref supported: {ref}')
    node = root
    for part in ref[2:].split('/'):
        node = node[part]
    return node


def errors(instance, schema: dict, root: dict | None = None, path: str = '$') -> list[tuple[str, str]]:
    """Return [(json_path, message)] for every violation."""
    root = root if root is not None else schema
    unknown = set(schema) - SUPPORTED
    if unknown:
        raise ValueError(f'schema uses unsupported keywords {sorted(unknown)} at {path}')
    out = []
    if '$ref' in schema:
        out += errors(instance, _resolve(root, schema['$ref']), root, path)
    if 'type' in schema:
        types = schema['type'] if isinstance(schema['type'], list) else [schema['type']]
        if not any(_type_ok(instance, t) for t in types):
            return out + [(path, f'expected {"/".join(types)}, got {type(instance).__name__}')]
    if 'const' in schema and instance != schema['const']:
        out.append((path, f'expected {schema["const"]!r}'))
    if 'enum' in schema and instance not in schema['enum']:
        out.append((path, f'{instance!r} not one of {schema["enum"]}'))
    if isinstance(instance, str) and 'pattern' in schema and not re.search(schema['pattern'], instance):
        out.append((path, f'{instance!r} does not match {schema["pattern"]}'))
    if _type_ok(instance, 'number'):
        if 'minimum' in schema and instance < schema['minimum']:
            out.append((path, f'{instance} < minimum {schema["minimum"]}'))
        if 'maximum' in schema and instance > schema['maximum']:
            out.append((path, f'{instance} > maximum {schema["maximum"]}'))
    if isinstance(instance, list):
        if len(instance) < schema.get('minItems', 0):
            out.append((path, f'needs at least {schema["minItems"]} items'))
        if 'maxItems' in schema and len(instance) > schema['maxItems']:
            out.append((path, f'allows at most {schema["maxItems"]} items'))
        if 'items' in schema:
            for i, item in enumerate(instance):
                out += errors(item, schema['items'], root, f'{path}[{i}]')
    if isinstance(instance, dict):
        for key in schema.get('required', []):
            if key not in instance:
                out.append((path, f'missing required {key!r}'))
        props = schema.get('properties', {})
        extra = schema.get('additionalProperties', True)
        for key, value in instance.items():
            if 'propertyNames' in schema:
                out += [(f'{path}.{key}', f'property name: {m}') for _, m in errors(key, schema['propertyNames'], root, path)]
            if key in props:
                out += errors(value, props[key], root, f'{path}.{key}')
            elif extra is False:
                out.append((f'{path}.{key}', 'unexpected property'))
            elif isinstance(extra, dict):
                out += errors(value, extra, root, f'{path}.{key}')
    return out


def check(instance, name: str, path: str = '$') -> list[tuple[str, str]]:
    root = load(name)
    return errors(instance, root, root, path)
