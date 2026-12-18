# Balíky třetích stran (mimo git)

| Balík | Verze | Licence | K čemu | Odkud |
|---|---|---|---|---|
| Human Base Meshes (Blender Studio) | 1.4.1 | CC0 | základ těla v šablonách pro sochání (`art/templates/`) | blender.org → Download → Demo Files → Asset Bundles |

Rozbal tak, aby existoval soubor
`art/source/vendor/human-base-meshes-bundle-v1.4.1/human_base_meshes_bundle.blend`.
Šablony pak vyrobí:

```bash
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P art/blender/setup/sculpt_template.py
```

Hotové šablony jsou v gitu, takže balík potřebuje jen ten, kdo je přegenerovává.
