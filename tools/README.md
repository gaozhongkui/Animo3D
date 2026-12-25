# 资源管线

App 运行时加载的一切都来自一个地方:**Supabase 桶里的 `index.json`**。除此之外没有第二份配置文件,
也没有任何需要手工登记的清单。这个目录里的脚本负责:把一个源模型或源舞蹈,变成 App 能加载的东西,
然后重新生成那份 index。

```
VRM/VRoid 模型 (.vrm/.glb) ──── auto_rig.py ─────────────▶ 绑定后 FBX
                                                                 │
无骨架模型 (Tripo3D/扫描件)  glb_to_fbx.py ─▶ 裸网格 FBX          │
                                                │                │
                                        [ mixamo.com ] ──────────┤
                                                                 │
                                             fbx_to_character.py ┤
                                                                 ▼
源舞蹈 (Mixamo .fbx)      fbx_to_mocap.py ─▶ mocap JSON   assets_src/characters/*.scn
                                                 │               │
                                                 │    compress_textures.swift
                                                 │    render_thumbs.swift
                                                 ▼               ▼
                                          make_catalog.py ──▶ dist/index.json
                                                              dist/upload/
```

**两条角色路线,按源模型有没有骨架分。** VRM/VRoid 自带完整人形骨架和作者画好的蒙皮,
`auto_rig.py` 只需要把骨骼改名就能直接用,一条命令、几秒钟,mixamo.com 完全不用碰。
没有骨架的模型(Tripo3D 生成、三维扫描)仍然只能走 Mixamo 的自动绑定 —— 那是这套管线里
**唯一**剩下的手工环节。

所有信息都从磁盘上真实存在的文件推导。没有白名单,也没有显示名对照表 —— **文件名就是名字**,
`The_Boss.scn` 在 App 里显示为 "The Boss"。想改显示名就改文件名。

---

## 新增角色 · VRM/VRoid(自动,推荐)

### 第 1 步 · 源模型 → 绑定后 FBX(一条命令)

```bash
python3 tools/auto_rig.py path/to/model.vrm -o rigged/Girl_D.fbx --albedo-gain 0.6
python3 tools/auto_rig.py tools/glb/*.glb -o rigged/ --albedo-gain 0.6      # 批量
```

七个 VRoid 实测:总共 6.5 秒,`all 19 required present`。

**为什么改个名字就够了。** VRM 的人形骨架是固定标准,`BoneScheme.mixamo` 要的 19 根和它严格一对一
(`J_Bip_C_Hips` → `mixamorig_Hips`、`J_Bip_L_UpperArm` → `mixamorig_LeftArm` …)。而 `PoseRetargeter`
是从「骨→子骨」的世界方向取静止朝向、再套 `delta * restWorldOrient`,骨骼 roll、骨长、A-pose 还是
T-pose 都不进结果 —— **只有名字要对上**。顺带保住了作者手绘的蒙皮权重,Mixamo 是重新解算的,
这就是它有时会把裙子跟着大腿拖走的原因。

四个不显眼但会静默出错的地方,脚本都处理了:

- **贴图必须先落到唯一路径再导出。** glTF 导入的图 `filepath` 是空的,而 FBX 导出器按 filepath 的
  basename 命名内嵌贴图 —— 空名全撞成一个文件。实测:31 张图全部解析到 `_10`(2048 的身体图),
  脸和头发在用身体的 UV 采样,而且**渲染出来"看着还行"**,不逐个材质比对根本发现不了。
- **`add_leaf_bones=True`**,和 `glb_to_fbx.py` 相反。VRM 的骨架末端就是 ToeBase 和每根指尖,而
  `fbx_to_character.py` 用 `ignore_leaf_bones=True` 导入,不给它们写出 `_end` 子骨就会被当叶子丢掉,
  `BoneScheme` 的 leftToe/rightToe 一没,踩地判定就废了。Mixamo 自己的骨架有 `Toe_End`,同一个道理。
- **`--albedo-gain`(线性光下乘系数)。** MToon 是 unlit 着色器,明暗**画在贴图里**,数值落在 PBR
  期待放反射率的位置上,而且上面没有余量了 —— 实测脸部皮肤 albedo 均值 0.913、99.8% 的像素 ≥0.85
  (现实里最白的石膏才 0.9),八个 Mixamo 角色是 0.22~0.49、0~10%。**灯还没开它就在裁剪点上**,
  调曝光救不回来,缺的是资产的余量。0.6 把七个模型全带回 0.35~0.50 / ≤5.5%,正好落在 Mixamo 那批
  区间内。注意这是**烘进贴图、不可逆**的。
- **朝向、落地、材质重建**全部复用 `glb_to_fbx.py` 的同一份函数(直接 import),所以两条路产出的
  角色站位和朝向一致,不会漂。

拿不准就先看输出行:身高 1.2~2.2、feet at 0、`all 19 required present`、贴图数非零。

### 第 2 步 · 绑定后的 FBX → App 角色

跳到下面的[「绑定后的 FBX → App 角色」](#绑定后的-fbx--app-角色),之后的步骤两条路完全一样。

---

## 新增角色 · 没有骨架的模型(仍需 Mixamo)

Tripo3D 生成的、三维扫描的、任何不带骨架的网格走这条。`auto_rig.py` 会直接报错拒绝这类文件,
它不猜骨架位置。

### 第 1 步 · 源模型 → 裸网格 FBX

```bash
python3 tools/glb_to_fbx.py path/to/model.vrm -o out/     # .vrm / .glb / .gltf 都支持
python3 tools/glb_to_fbx.py tools/glb/*.glb -o out/       # 批量
```

产出**没有骨架也没有蒙皮,这是故意的**:Mixamo 的自动绑定一旦发现 FBX 里已经有骨架就会**跳过绑定**
直接把模型退回来,白跑一趟。蒙皮是第 2 步从 Mixamo 那边回来的。

这一步解决了三个容易漏掉的坑:

- **材质重建为 Principled BSDF。** VRM/MToon 材质导入后是 `Emission + Transparent + Mix Shader`
  拼的,节点树里**根本没有 Principled 节点**;而 FBX 导出器是从 Principled 往回找基色贴图的,
  所以它一张都导不出去,传到 Mixamo 就是个灰模。实测一个 VRoid GLB:修之前内嵌 0 张,修之后 15 张。
- **剔除无材质的辅助网格。** 每个 VRoid 导出都带一个 `Icosphere`(42 顶点、无材质、以原点为中心
  半径 1)。它会主导包围盒,导致按它算落地时**把角色整体抬高了 1 米**,Mixamo 会对着空气绑骨架。
- **缩放烘进网格 + 脚底归到原点。** glTF 是米、FBX 是厘米,而 Mixamo 是从地面往上建骨架的。
- **源模型背对镜头时转 180°。** Mixamo 预览和绑定的是朝 FBX **+Z** 的角色。而 VRM 朝 glTF +Z,
  被 Blender 的 glTF 导入器映射成 Blender +Y,再经标准 FBX 导出映射成 **−Z** —— 正好反了,
  所以每个 VRoid 上传都是背对着 Mixamo,**那 6 个绑定标记点会全放到错误的一侧**。
  这比"看着别扭"严重,是会导致绑定结果错误的。Mixamo 自己的模型本来朝向就对,不会被动。

  判别依据是**骨骼名**(`J_Bip_*` = VRM、`mixamorig*` = Mixamo),在剥掉骨架**之前**读。
  几何依据在这里行不通:"脚趾朝前"对 T-pose 成立、对已摆姿势的模型失效 —— 实测同为 Mixamo 骨架,
  T-pose 的 X Bot 指向 −Y,而处于跳舞姿势的 Strut Walking 指向 +Y,两者矛盾。
  识别不出的骨架不会被转,但会打印警告;用 `--face-flip` / `--no-face-flip` 手动覆盖。

上传前先看一眼输出,要盯的是身高合理(1.2~2.2m)、脚底约 0、贴图数非零:

```
24386148582032405.fbx  2.8 MB  3 mesh, 27429 tris, 15 textures, 15 mats rebuilt,
                               1 helpers dropped, height 1.67, feet at -0.000,
                               src rig=vrm, faced=turned, rig=removed, anim=stripped
```

`faced=turned` 表示做了朝向翻转;`faced=as-is` 表示判定为本来就朝对了。

### 第 2 步 · Mixamo(唯一需要手工操作的环节)

把 `out/` 里的 FBX 逐个传到 [mixamo.com](https://www.mixamo.com),放 6 个自动绑定标记点
(**A-pose 可以,不需要改成 T-pose**),然后下载:

- **格式:FBX Binary** —— 不要 FBX ASCII,不要 glTF
- **姿势:With Skin** —— "Without Skin" 是给纯动画下载用的,这条管线会直接拒绝那种文件

**上传后先看一眼 Mixamo 的预览:应该是正脸。** 如果看到的是后脑勺,说明朝向判别在这个模型上没生效,
用 `--face-flip` 重新转一遍再传。背对着放标记点会得到一个绑错的骨架,而那要等到进 App 跳起来才看得出。

**下载后先改成你想要的名字再进下一步** —— 文件名会同时成为角色的显示名和资源 key。

### 第 3 步 · 绑定后的 FBX → App 角色
<a id="绑定后的-fbx--app-角色"></a>

```bash
python3 tools/fbx_to_character.py rigged/Girl_D.fbx --key Girl_D
python3 tools/fbx_to_character.py rigged/*.fbx --all        # key 由文件名推导
```

产出落到 `assets_src/characters/`,也就是 `make_catalog.py` 读取的目录。

**这一步不能跳过**,两个原因都是静默失效的:

- `SCNScene(url:)` 只读 `.scn` 和 `.usdz`,**不读 FBX**。
- Mixamo 的骨骼名是 `mixamorig:Hips`(**冒号**),而 `BoneScheme.mixamo` 认的是 `mixamorig_Hips`
  (**下划线**)。那个下划线不是谁定的规范,而是 **USD 在净化 prim 名时把冒号替换掉的结果**。
  直接拿 Mixamo 的 FBX 用,`PoseRetargeter` 一根骨骼都找不到,音乐照放而角色全程停在绑定姿势。

`import_scene.fbx(automatic_bone_orientation=False)` 这个参数是关键:Blender 的自动定向会重写
bone roll,而重定向器是从骨骼**自身轴向**读取每根肢体的静止方向的,骨骼被重新定向过之后,
同一支舞在这个角色身上的结果就和其他角色不一样。

脚本会对两种常见错误直接报错:*no armature* 说明下载时选了 "Without Skin";
*mesh is not bound to the armature* 说明绑定没成功。

> **另一条没有实现的路(仅备忘)**
>
> VRoid 模型自带完整骨架和蒙皮,唯一不能用的原因是骨骼名。而 VRM 的人形骨骼是固定标准,
> 和 `BoneScheme.mixamo` 需要的 19 根是严格一对一的 —— 已实测确认全部存在
> (`J_Bip_C_Hips`、`J_Bip_L_UpperArm`、`J_Bip_L_ToeBase` …)。
> 所以理论上可以**离线改骨骼名**,保留原生蒙皮、完全跳过 Mixamo,把 7 次手工操作变成 1 条命令。
>
> 可行性有历史证据:项目里原来就有 `BoneScheme.vrm`,`PoseRetargeter` 当时就是用 Mixamo 的
> mocap 位置数据驱动 VRoid 骨骼的,而重定向器是 body-frame 局部坐标系、与骨骼朝向无关的设计。
>
> **目前没有实现**,记在这里是因为它影响排期判断:如果角色数量继续增长,这条路省掉的手工成本是线性的。

### 第 4 步 · 纹理压缩(别跳过)

```bash
swiftc -O tools/compress_textures.swift -o /tmp/compress_textures
/tmp/compress_textures assets_src/characters assets_src/characters/*.scn
```

Mixamo 下载回来的贴图是原尺寸,而角色模型**约 93% 的体积是贴图**:Remy 原来 58MB,其中 54MB 是
21 张未压缩 PNG(单张最大 6MB),而网格只有 1.9 万顶点。八个角色实测:**179MB → 32MB,-82%**。
另外 **Supabase 免费版单文件上限 50MB** —— Remy 58MB 就是因此传不上去的,这个脚本正是为它写的。

两个行为值得知道:

- **alpha 是扫描像素决定的,不看声明的通道。** Mixamo 的 PNG 不管有没有透明像素都是 RGBA,
  只看声明的话所有图都得留 PNG,只能压到 -64%。真正扫过像素后是 -90%,而真有镂空的贴图
  (头发、睫毛)仍然保留 PNG。
- **幂等。** 已压缩的贴图会被识别并跳过,重复跑不会 JPEG 转 JPEG 一次次劣化。

它还会施加 **roughness 抬底**(默认 0.45)。部分模型的 roughness 是**贴图**驱动的,
而 `sanitizeMaterials` 里那个下限只在 roughness 是标量时生效 —— 所以那些 authored 在 0.20~0.32
的贴图从来没被钳过,在舞台主光下就是一身湿塑料。

### 第 5 步 · 渲角色卡图

首页、角色库和创作流程优先显示随应用打包的 768 × 768 透明半身照。新增或替换角色模型后，在支持 Metal 的 Mac 上从仓库根目录运行以下命令。

```bash
swift tools/render_portraits.swift Animo3D/Res/portraits assets_src/characters/*.scn
```

输出文件名为 `portrait_<Id>.png`。也可以只传入变更的模型。调整取景或手臂姿势仅影响卡片，源模型保持不变。删除内置角色时一并移除对应的半身照。

远端目录仍使用下方的全身缩略图，供没有随包半身照的角色使用。

```bash
swiftc -O tools/render_thumbs.swift Animo3D/Core/Motion/PoseRetargeter.swift Animo3D/Rendering/Characters/MixamoBoneMap.swift \
    -o /tmp/render_thumbs
/tmp/render_thumbs characters assets_src/thumbs assets_src/characters/*.scn
```

全身缩略图每张约 40 KB。缺少两种卡图时，应用才会尝试读取模型并在设备上渲染。

`render_thumbs` 的 `dances` 模式仅用于检查动作。

### 第 5 步补充 · 生成舞蹈封面和首页预览

在支持 Metal 的 Apple Silicon Mac 上，从仓库根目录运行以下命令。工具复用 App 的骨骼映射和动作播放器，`OFFLINE_ART` 用于跳过实时播放和 VRMKit 依赖。

```bash
swiftc -D OFFLINE_ART -target arm64-apple-macosx14.0 \
    Animo3D/Rendering/Animation/AnimationPlaybackClock.swift \
    Animo3D/Rendering/Animation/VRMAnimationClip.swift \
    Animo3D/Rendering/Animation/VRMAnimationPlayer.swift \
    Animo3D/Rendering/Characters/MixamoBoneMap.swift \
    tools/render_dance_art.swift -o "$TMPDIR/render_dance_art"
"$TMPDIR/render_dance_art" assets_src/characters Animo3D/Res/danceArt assets_src/dances/*.vrma
```

每支舞生成一张 540 × 690 的透明封面 `cover_<Id>.png`。当前 67 支舞均有封面。工具中 `featured` 指定首页六支舞的角色，每支另生成 10 帧 210 × 268 的 `gesture_<Id>_0.png` 至 `gesture_<Id>_9.png`，整段共用取景范围。

可以只传入变更的 VRMA 文件。更换首页舞蹈时同步更新 `featured`，重新渲染并清理不用的预览帧。选舞页默认显示本地封面，选中后再尝试播放当前角色的动作。新上架但尚未打包封面的舞蹈仍可在设备上渲染。

### 第 6 步 · 发布

见下面的[发布](#发布)。

---

## 新增舞蹈

一支舞就是一个文件:`assets_src/dances/<Name>.json`,里面是源舞者 33 个关节世界坐标的逐帧采样,
由 `PoseRetargeter` 映射到当前表演的角色身上。**一支舞通用于所有角色**,
`make_catalog.py` 直接从里面读出时长。

### 第 1 步 · 从 Mixamo 下载

下载弹窗:

| 项 | 选什么 |
|---|---|
| Format | **FBX Binary(.fbx)** |
| Skin | **Without Skin** |
| Frames per Second | **30** |
| Keyframe Reduction | **none** |

角色页上的 **In Place 不要勾**。

依据是量现存语料得出的:44 支 fps 全是 30;水平位移中位数 0.52m、最大 2.28m,所以当初就不是
In Place,而 retargeter 是拿本支舞自己的首帧当位移基准的。Keyframe Reduction 必须关 —— 这是
**逐帧采样**的格式,丢掉的帧没有地方插值补回来。

### 第 2 步 · FBX → mocap JSON

```bash
python3 tools/fbx_to_mocap.py "Salsa Dancing.fbx"          # -> assets_src/dances/Salsa_Dancing.json
python3 tools/fbx_to_mocap.py downloads/*.fbx              # 批量
python3 tools/fbx_to_mocap.py --check assets_src/dances/*.json   # 只校验
```

**文件名就是舞蹈显示名。** 浏览器的重名后缀会转成语料自己的写法:`Hip Hop Dancing (7).fbx` →
`Hip_Hop_Dancing_7`(仓库里本来就有 `Dancing_1`、`Swing_Dancing_4` 这种)。丢掉那个数字的话,
一个下载目录里的每一支 `Hip Hop Dancing (n)` 都会覆盖前一支。

转完会自动拿产物对着现存语料做一致性校验,不过关会指出具体哪一项。

格式的每一条都是量出来的,不是猜的:

- **33 个槽位里只有 12 个有值** —— 11~16(肩肘腕)、23~28(胯膝踝),另外 21 个是零占位,
  编号来自 BlazePose(摄像头那条路会填满 33 个)。翻遍 8 支的每一帧,没有第 13 个索引非零过。
- **Z 轴向上**:踝 0.15、胯 0.84、肩 1.45,x/y 跨在零两侧。那就是 Blender 自己的世界坐标,
  FBX 导入器直接给的,不用转轴。
- **米制**。Mixamo 写的是厘米,Blender 导入器按 0.01 缩放。
- **位移保留**,理由见上。

两个坑,脚本都处理了:

- Mixamo 的骨骼名不总是一样:`mixamorig:Hips`、`mixamorigHips`、`mixamorig9Hips` 都出现过,
  匹配前用 `^mixamorig[:_]?\d*` 剥掉前缀。
- "Without Skin" 的 FBX 没有 bind pose。这个脚本用不到 —— 它读的是**每帧姿态骨架的世界坐标**;
  真碰到 rest 塌掉的文件,改下 "With Skin" 就绕开了。

### 第 3 步 · 源骨架比例的影响(知道就行,不用处理)

Mixamo 下载动画时用的是**当前选中角色的骨架**,换个角色比例就变。实测:仓库那 44 支躯干长度
0.54~0.64,另一批下载是 0.29~0.33 —— 短一半。`PoseRetargeter` 的髋部位移是按躯干长度归一化的,
所以短躯干那批的髋部起伏会被放大约 1.9 倍。上机看不出问题(反而更贴地),肢体姿态因为只用方向
所以完全一致 —— 但如果哪天发现某批舞"晃得比别的厉害",这里是原因。

### 第 4 步 · 内置那支要跟着换

`Animo3D/Res/builtin/mocap_<Id>.json` 是打进 App 包里的离线兜底,`make_catalog.py` 从这个目录
读出 `builtin` 写进 index。**App 取资源是包内优先**,所以换掉 `assets_src/dances/` 里的同名文件
而不换包内那份,结果是「卡片按 index 写 6 秒、实际放包内那支 18.6 秒」。换完必须重新出包,
只传桶不生效。

---

## 发布

```bash
python3 tools/make_catalog.py \
    --base-url "https://<project>.supabase.co/storage/v1/object/public/models/"
```

产出:

- `dist/index.json` —— 完整目录,约 7KB。`revision` 自动 +1。
- `dist/upload/` —— 和桶完全一致的目录树。把这个目录的**内容**(不是目录本身)拖进桶根。

```
dist/upload/index.json
dist/upload/characters/char_<Id>.scn
dist/upload/dances/mocap_<Id>.json
dist/upload/thumbs/thumb_<Id>.png
```

桶必须是 **Public**(Storage → 该桶 → Edit bucket → Public bucket)。
下面两个开关**保持关闭**:"Restrict file size" 会挡住较大的模型;`.scn` 通常被识别为
`application/octet-stream`,开 MIME 白名单会直接传不上去。

**签名 URL 是刻意不支持的。** URL 里带 token 就会过期,而已发布的版本无法自救 ——
到期那天 index 会对所有人同时失效。

### 什么进 index,什么不进

| | 位置 | 原因 |
|---|---|---|
| 角色模型 | 远端 | 大,而且会持续新增 |
| 舞蹈 clip | 远端 | 同上 |
| 角色卡图 | 远端 | 新增角色时必须能跟着下发 |
| **舞蹈卡图** | 内置 | 本地封面和热门舞蹈预览帧随 App 发布 |
| **音乐** | 内置 | 4 个固定文件;包内那份本来就优先命中,列进去只是白传 14MB |
| **内置角色 + 舞蹈** | 内置,并在 index 里声明 | 让首启零下载也能完整表演一支舞 |

`Res/builtin` 放的就是这一对,而 `make_catalog.py` **读那个目录**来填 index 的 `builtin` 字段。
它以前是两个手写的 Swift 常量,而且已经漂移了:舞蹈声明成 `Arms_Hip_Hop_Dance`,
包里的 clip 却是 `Hip_Hop_Dancing` —— 所以每一次首启的默认选择都在下载。

### 上传之后

index 的响应头是 `cache-control: max-age=3600`,所以重传后 CDN 上最长可能有一小时是旧的。
App 请求它时带了一个**按 5 分钟分桶的 cache-buster**,把这个窗口压到 5 分钟;
资源对象保持完整一小时缓存 —— 它们大且内容稳定。

注意 Supabase 面板**不会覆盖已存在的对象** —— 传新 index 之前要先**删掉桶里的 `index.json`**,
否则它会被静默跳过,App 继续读旧的 revision。

---

## 校验

```bash
swiftc -O tools/inspect_model.swift -o /tmp/inspect
/tmp/inspect assets_src/characters/Girl_D.scn
```

它会**用 App 完全相同的方式**通过 SceneKit 加载模型,报告它到底能不能用。一个在 Blender 或
预览里打开都正常的模型,进到 SceneKit 里仍然可能没有材质或骨架塌陷,而那只有从这里才看得见。

```
Girl_D.scn
  ok   rig: mixamo  nodes: 57  meshes: 2  skinned: 2
  ok   all 5 key bones present
  ok   2 materials, all textured
  ok   stands 1.51 m tall once upright
  ok   4.0 MB
```

- **`skinned: 0` 是致命的** —— 骨骼会动,身体不跟着动。
- **`rig: vrm`** 意味着骨骼名还是 `J_Bip_*` —— App 里已经没有任何代码读它了。
  这说明 `auto_rig.py` 那一步被跳过了(或者拿 `glb_to_fbx.py --keep-rig` 直接转的),重跑 `auto_rig.py`。

改动管线时的回归验证手法:**把仓库里已有的角色重新转一遍再对比。**
`X Bot` 走完第 1~3 步能精确复现出货的 `X_Bot.scn` —— 同样的 rig、2 网格 2 蒙皮、1.51m、4.0MB,
连鞋底偏移 0.1992 都一致。

---

## 约束与坑

- **舞蹈只有 `.vrma` 一种格式。** 旧的 mocap JSON(12 关节世界坐标 + `PoseRetargeter` 拟合 8 根
  肢体骨)连同 `fbx_to_mocap.py` 一起删了,`MocapClip`/`MocapPlayer` 也删了。要翻旧账看
  `git show 01a1de0^`。加新舞只有一条路:Mixamo 下 FBX → `fbx_to_vrma.py`。
- **目录也换 bucket 了。** `RemoteAssets.indexBase` 指向 `vrm-models`,不再是 `models`。
  旧 bucket 留着给还没更新的老版本用(它们读不了 `.vrma`),两边互不干扰。
- **`make_catalog.py` 的角色部分只扫 `.scn`。** `fbx_to_character.py` 默认输出 `.scn`,走正常流程没问题;
  但用 `--format usdz` 产出的角色生成器看不到 —— 尽管 App 本身能正常加载 usdz。
- **Supabase 免费版单文件 50MB。** 记得跑纹理压缩。
- **App 运行时只认 Mixamo 骨骼名这一种。** VRM 模型仍然能用,但改名发生在**离线**的
  `auto_rig.py` 里,进 App 的永远是 `mixamorig_*`。Mixamo 也仍然是动作素材的来源,同样只在离线这一侧。
- **`.vrma` 里的骨骼名是 VRM 1.0 人形骨名,不是 `mixamorig_*`。** 这是故意的:一支舞按人形骨名
  索引,`MixamoBoneMap.humanoid` 负责在运行时翻译成本项目角色的节点名。所以**一个文件驱动所有角色**,
  跟它是在哪个骨架上录的无关。
- **`PoseRetargeter` 不会因为换了 `.vrma` 就废弃。** 实时摄像头/视频驱动那条路没有"片子",
  MediaPipe 每帧给 33 个 landmark,把它变成骨骼旋转的只有它。存档舞蹈走 clip,实时驱动走 landmark。
- **Debug 和 Release 配了两个不同的 `DEVELOPMENT_TEAM`**,而 bundle id 相同。
  同一台设备上装了一个再装另一个会在签名主体上冲突。
- **代码里一律不出现中文** —— 注释、UI 文案、多语言都不要(多语言支持 en/de/es/fr/ja/ko/pt,
  刻意不含 zh-Hans)。**本文档这类给人看的说明文件不受此限。**

---

## 脚本速查

| 脚本 | 作用 |
|---|---|
| `auto_rig.py` | VRM/VRoid → Mixamo 命名的绑定后 FBX(**替代 glb_to_fbx + mixamo.com 两步**);`--albedo-gain` 压 MToon 过亮的贴图 |
| `glb_to_fbx.py` | `.vrm`/`.glb`/`.gltf` → 供 Mixamo 自动绑定的裸网格 FBX(只有**没骨架**的模型才需要) |
| `fbx_to_character.py` | 绑定后的 FBX → `assets_src/characters/` 下的 `.scn`/`.usdz` |
| `fbx_to_vrma.py` | Mixamo 动画 FBX → `assets_src/dances/` 下的 `.vrma`(全身 52 根骨,含手指);`--check` 校验 |
| `compress_textures.swift` | 压缩 `.scn` 内嵌贴图;幂等;附带 roughness 抬底 |
| `render_thumbs.swift` | 离线卡图(`characters` 模式进管线;`dances` 模式只是预览辅助) |
| `render_portraits.swift` | 为角色库生成透明半身照 |
| `render_dance_art.swift` | 生成舞蹈封面和热门舞蹈预览帧 |
| `inspect_model.swift` | 用 App 的方式加载模型并报告是否可用 |
| `make_catalog.py` | 按磁盘现状生成 `index.json` 和上传目录树 |
| `make_sky.py` | 从一张照片生成户外天空全景图(2:1 等距柱状);普通天空平铺三次,带主体(太阳)的照片用 `--span` 只占一段方位角,见下 |
| `make_icon.swift` | App 图标 |
| `make_promo.swift` | App Store 截图;产物不进包 |

### 舞蹈分类

分类在 `assets_src/dances/categories.json` 里**人工维护**，`make_catalog.py` 读它、写进
`index.json` 的 `danceCategories` 和每支舞的 `categories`。

```json
{
  "categories": [
    { "id": "hiphop", "name": "Hip Hop" },
    { "id": "latin",  "name": "Latin & Social" }
  ],
  "dances": {
    "Hip_Hop_Dancing": ["hiphop"],
    "Samba_Dancing":   ["latin"]
  }
}
```

- `categories` 的**顺序就是 App 里标签的顺序**，加一类只要加一行。`name` 写英文，App 负责本地化。
- `dances` 是 舞蹈 id → 分类 id 数组，**可以多选**。舞蹈 id 就是 `assets_src/dances/` 下的文件名去掉 `.vrma`。
- **没写到的舞蹈不属于任何分类**，只出现在「全部」里。这不是错误——清单里先有舞、后有人归类是常态；
  `make_catalog.py` 会把这些列出来提醒。写了但分类 id 不存在才是错误，会进 problems。

**为什么必须人工标**：名字是 Mixamo 原样带过来的。`Hip Hop Dancing 3` 能看出来，`Dancing 1` 看不出
任何东西，按名字猜错比不猜更糟。当前 67 支里有 65 支归好了，`Dancing` 和 `Dancing_1` 这两支需要人眼
看一下再填。

顺带一提，归类时会发现一件事：**有 11 支根本不是舞**（`Victory`、`Victory_Idle*`、`Golf_Putt_Victory*`、
`Sitting_Victory`、`Excited`、`Thriller_Idle`），它们是 Mixamo 的庆祝/待机动作，所以单独归到
`moves`（Moves & Poses）而不是混在舞蹈里。

### 场景(stage)的下发格式

`index.json` 里的 `stages` 段就是服务端下发的场景列表。**内置的 Daylight 和 Sunset 不在里面**——
它们的参数是在设备上实测调出来的、要在断网时也能用、而且固定排在选择页最前面，所以留在 App 内。
这个列表是排在它们后面的那些。

一个场景**就是一张图**：

```json
"stages": [
  {
    "id": "Night_City",
    "name": "Night City",
    "sky": "stages/sky_Night_City.jpg",
    "thumb": "stages/thumb_Night_City.jpg",   // 可选，没有就由 App 从天空图裁一块
    "override": { "fogFar": 14 }              // 可选，几乎都不该有，见下
  }
]
```

**为什么只要一张图**：雾色、太阳的方位与仰角、key/rim 的颜色、四盏灯的强度、相机白点与 bloom，
全部是加载时从这张图上量出来的（地平线行的平均色、全图最亮点的位置与颜色、上半球平均亮度、
亮度 p99）；同时这张图会挂成 `lightingEnvironment`，角色直接被这片天空照亮。所以换一张天空，
冷暖和明暗自动就对了。

**`override` 是兜底，不是常规配置**。某张图自动量出来偏了（比如天上有一大片高亮云被当成太阳），
就在这里只写那几个字段覆盖掉，不用发版。没写的字段继续用量出来的值。

**加一个场景的完整流程**：

```bash
# 1. 原图 → 2:1 等距柱面 dome（参数含义见上一节，这一步不能省）
python3 tools/make_sky.py <原图> -o assets_src/stages/Night_City.jpg \
    --horizon <行号> --ground <行号> --span 110 --sun-azimuth 0.758 --sun-elevation 6.5

# 2. 重新生成 index.json 并铺出上传目录
python3 tools/make_catalog.py --base-url <桶地址> --stage dist/upload

# 3. 把 dist/upload 的内容传进桶
```

**别跳过第 1 步**：手机相机拍的照片既不是 2:1 也不是全景，直接下发的话太阳会被扯成椭圆、方位角
对不上相机、太阳还多半在画面外——这几条算法救不了，必须在上传前处理掉。

### 舞台天空 dome 的生成命令

两个 dome 都在 `Animo3D/Res/`，源图在 `data/source/`。参数不是随便填的，重生成请照抄：

```bash
# 白天(Daylight)：普通蓝天照片，沿方位角平铺三次
python3 tools/make_sky.py data/source/sky_source.jpg -o Animo3D/Res/sky_dome.jpg

# 夕阳(Sunset)：长焦日落照片，只占 110° 方位角，背面用它自己的边缘色续上
python3 tools/make_sky.py data/source/sky_sunset.jpg -o Animo3D/Res/sky_dome_sunset.jpg \
    --horizon 2080 --ground 2560 --span 110 --sun-azimuth 0.758 --sun-elevation 6.5
```

几个参数为什么是这些值（实测，别凭感觉改）：

- `--horizon/--ground`：自动分带靠"天是蓝的"判断，日落图不蓝，必须手填行号。
- `--span 110`：整张拉满 360° 会把太阳扯成椭圆。只占一段方位角、保持原图长宽比，太阳才是正圆。
- `--sun-azimuth 0.758`：**SceneKit 把等距柱面背景钉在世界坐标上，舞台相机正对贴图的 u≈0.736**（四色象限测试图实测）。水平视场只有 ±10°，太阳放在中心右侧约 8° 处，既在画面里又不被角色挡住。
- `--sun-elevation 6.5`：相机是按跳舞的人取景的，**地平线以上只看得到约 10° 天空**。照实摆太阳在 22.5°，整个在画面上沿之外。这个参数自动找最亮点再整体下移，照片里的城市和水面沉到地平线以下，被舞台地面挡住。

改完 dome 记得同步 `CharacterSceneController.Stage` 里那个场景的 `horizon`（脚本会打印 `horizon colour`），它就是雾色——不同步的话地面远端会淡入一个和天空不同的颜色，地平线上出现一条硬边。


## 应用代码目录

应用 Swift 文件按职责组织，Xcode 会通过文件系统同步分组自动显示这些目录：

| 目录 | 内容 |
| --- | --- |
| `Animo3D/App` | 应用入口、导航、启动页 |
| `Animo3D/Features` | 首页、角色库、工作室、视频驱动、社区、个人页、作品、预览、订阅、录制和 AR 页面 |
| `Animo3D/Core/Assets` | 素材目录、下载、导入存储、场景素材和加载错误 |
| `Animo3D/Core/Motion` | 姿态识别、骨架和动作映射 |
| `Animo3D/Rendering` | 3D 场景、动画、角色解析、AR 视图和缩略图 |
| `Animo3D/Shared` | 公共 UI、工具、设备性能分级和统计 |
| `tools/tests` | 独立回归测试与测试替身 |
| `tools/storekit/Animo3D.storekit` | 本地月付与永久版购买配置 |

业务文件名和 Swift 类型名保留，资源仍位于 `Animo3D/Res`、`Animo3D/Resources` 和 `Animo3D/Assets.xcassets`。测试脚本中的源文件路径已同步到新目录。

## 视频导入与会话回归

```bash
ANIMO_TEST_ARTIFACTS=/private/tmp/Animo3D-video-drive-artifacts \
  bash tools/run_video_drive_tests.sh SIMULATOR_UDID
```

测试直接编译视频文件所有权、导入存储、错误提示和播放分析视图模型，使用实际 AVFoundation 视频文件、播放器、视频输出和 DisplayLink；识别服务由可暂停的测试替身代替，以稳定复现旧推理延迟返回的情况。

覆盖 512 MB 文件复制、失败替换与重试、取消及过期导入清理、视频可播放性验证、元数据准备期间退出、切换视频、过期推理丢弃、识别串行执行、循环播放时间戳、资源释放和英德文错误提示。该脚本不替代真机上的 iCloud 视频下载和识别效果检查。

## 作品预览与失败恢复回归

```bash
ANIMO_TEST_ARTIFACTS=/private/tmp/Animo3D-works-artifacts \
  bash tools/run_works_recovery_tests.sh SIMULATOR_UDID
```

测试使用实际 AVFoundation 视频、ImageIO GIF 编码和播放器，覆盖缩略图缓存与并发限制、文件覆盖后的缓存更新、列表单元格复用、退出页面和取消操作后的过期回调、删除失败重试、GIF 导出失败与临时文件清理，以及分享期间的文件保留。失败和延迟通过可控测试替身注入，错误提示另有英文、德文截图。

## 本地音乐导入回归

```bash
ANIMO_TEST_ARTIFACTS=/private/tmp/Animo3D-music-artifacts \
  bash tools/run_music_import_tests.sh SIMULATOR_UDID
```

使用实际 WAV 和项目自带的 M4A 音频，验证同名文件原子替换、复制或提交失败时保留旧音乐、无效音频拒绝导入、临时目录清理、后台复制与取消、中文文件名、文件选择取消及七种语言的错误提示。模拟器测试不替代真机上 iCloud 和第三方文件提供商的访问检查。
