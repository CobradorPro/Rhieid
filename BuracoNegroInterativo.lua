--!nocheck
--[[
================================================================================
        ✦  B U R A C O   N E G R O   I N T E R A T I V O  ✦   (AAA FX)
        LocalScript ÚNICO em Luau — Roblox Studio — sem ModuleScripts/plugins
================================================================================

COMO INSTALAR
-------------
1. No Explorer, vá em:  StarterPlayer > StarterPlayerScripts
2. Insira um objeto "LocalScript".
3. Apague o conteúdo dele e cole TODO este arquivo.
4. Rode o jogo (F5) e pressione  Q  (PC) ou toque no botão redondo (mobile).

O QUE ESTE SCRIPT FAZ
---------------------
• Cria um buraco negro ~10 studs à frente do personagem.
• Disco de acreção em camadas girando rapidamente (velocidade diferencial).
• Partículas brilhantes orbitando com trilhas (Trail) + partículas sendo sugadas.
• Distorção visual: esfera de vidro (refração real) + camada ForceField pulsante.
• Brilho roxo/azul (Neon + PointLight + Bloom).
• Animações suaves a 60 FPS: RunService.RenderStepped para os visuais + passo
  fixo de 1/60 na simulação (comportamento idêntico em qualquer framerate).
• Cresce lentamente durante 5 segundos (curva suavizada).
• Atrai Parts próximas com força CRESCENTE; elas primeiro ORBITAM e depois
  espiralam para dentro; quanto mais perto, mais rápida a órbita.
• Objetos maiores (mais massa) resistem mais à gravidade.
• No centro: desaparecem com explosão de partículas + tremor extra.
• Linhas de energia (Beams curvos) ligando objetos ao buraco negro.
• Ondas de choque periódicas (anéis de energia expandindo).
• Camera Shake proporcional à proximidade (ruído Perlin suave).
• Desfoque + mudança de FieldOfView (efeito dolly-zoom).
• Pós-processamento: BlurEffect, ColorCorrectionEffect, BloomEffect e
  DepthOfFieldEffect (todos criados e removidos pelo próprio script).
• Sons que aumentam de intensidade conforme o buraco negro cresce.
• Jatos relativísticos nos polos (bônus visual).

NOTAS IMPORTANTES DE DESIGN
---------------------------
• 100% CLIENTE: nada é replicado ao servidor. Para atrair objetos sem brigar
  com a física do servidor, o script CLONA a Part localmente, esconde a
  original com "LocalTransparencyModifier" (propriedade puramente visual e
  local) e anima o clone. Ao final, tudo é restaurado — o mundo real nunca é
  alterado. É a técnica mais estável para um efeito de habilidade client-side.
• PERFORMANCE: o "rig" (todas as peças do buraco negro) é construído UMA vez e
  reaproveitado; entre usos ele fica com Parent = nil. Os anéis são Models
  movidos com PivotTo/ScaleTo (1 chamada por anel, em vez de 1 por peça).
  A varredura de objetos usa workspace:GetPartBoundsInRadius (espacial, rápido)
  com throttle, e a qualidade cai automaticamente em dispositivos touch.
• Todos os parâmetros ficam em CONFIG, logo abaixo. Mexa à vontade.
================================================================================
]]

--==============================================================================
-- 01. SERVIÇOS E REFERÊNCIAS BÁSICAS
--==============================================================================

local Players             = game:GetService("Players")
local RunService          = game:GetService("RunService")
local UserInputService    = game:GetService("UserInputService")
local TweenService        = game:GetService("TweenService")
local Lighting            = game:GetService("Lighting")

local jogador = Players.LocalPlayer
if not jogador then
	warn("[BuracoNegro] Este script precisa ser um LocalScript (ex.: StarterPlayerScripts).")
	return
end

-- A câmera pode não existir no primeiro instante; buscamos com segurança.
local function pegarCamera()
	return workspace.CurrentCamera
end

--==============================================================================
-- 02. CONFIGURAÇÃO — ajuste tudo por aqui
--==============================================================================

local CONFIG = {
	--------------------------------------------------------------------- controles
	TECLA              = Enum.KeyCode.Q,        -- tecla no PC
	TECLA_GAMEPAD      = Enum.KeyCode.ButtonY,  -- botão no controle (bônus)
	BOTAO_SEMPRE       = false,                 -- true = mostra botão também no PC

	------------------------------------------------------------------ posicionamento
	DISTANCIA_SPAWN    = 10,    -- studs à frente do personagem
	ALTURA_SPAWN       = 2.5,   -- deslocamento vertical do centro
	INCLINACAO_X       = 14,    -- graus: inclinação do disco de acreção
	INCLINACAO_Z       = 8,

	------------------------------------------------------------------- tempo de vida
	TEMPO_CRESCIMENTO  = 5.0,   -- cresce lentamente durante 5s (pedido do briefing)
	TEMPO_VIDA         = 13.0,  -- duração total antes do colapso (inclui crescimento)
	TEMPO_COLAPSO      = 1.6,   -- implosão final
	TEMPO_SAIDA        = 1.3,   -- fade do pós-processamento/câmera + onda final
	COOLDOWN           = 2.5,   -- espera entre usos

	------------------------------------------------------------------------ escala
	ESCALA_INICIAL     = 0.10,  -- tamanho relativo ao nascer
	RAIO_NUCLEO        = 2.6,   -- raio final do horizonte de eventos (studs)
	RAIO_DISCO         = 15.0,  -- raio final do disco de acreção (studs)

	------------------------------------------------------------------- gravidade FX
	RAIO_INFLUENCIA    = 65,    -- alcance da atração (studs)
	FORCA              = 900,   -- intensidade base da "gravidade" visual
	FORCA_MIN          = 0.22,  -- fração da força no início do crescimento
	VEL_ORBITA         = 11.0,  -- velocidade angular base (rad/s * studs^0.8)
	VEL_RADIAL_MAX     = 46,    -- limite de velocidade de queda (studs/s)
	ATRASO_ORBITA      = 0.55,  -- segundos orbitando antes de começar a cair
	ACHATAMENTO        = 1.5,   -- velocidade com que objetos entram no plano do disco

	-------------------------------------------------------------------- seleção de Parts
	MAX_OBJETOS        = 26,    -- teto de objetos capturados ao mesmo tempo
	TAMANHO_MAX_EIXO   = 14,    -- ignora Parts com qualquer eixo maior que isso
	CAPTURAR_ANCORADOS = true,  -- também "puxa" (visualmente) Parts ancoradas
	MASSA_REF          = 12,    -- massa de referência para calcular resistência
	RESISTENCIA_MIN    = 0.55,  -- objetos leves
	RESISTENCIA_MAX    = 3.60,  -- objetos pesados resistem MUITO mais
	INTERVALO_SCAN     = 0.18,  -- segundos entre varreduras (throttle)
	TAG_IGNORAR        = "IgnorarBuracoNegro", -- atributo booleano p/ excluir Parts

	------------------------------------------------------------------------- linhas
	MAX_LINHAS         = 10,    -- beams de energia simultâneos

	-------------------------------------------------------------------- ondas de choque
	INTERVALO_ONDA     = 2.1,   -- período entre ondas
	DURACAO_ONDA       = 1.15,
	RAIO_ONDA          = 3.4,   -- multiplicador do raio do disco

	------------------------------------------------------------------------- câmera
	SHAKE_MAX          = 0.95,  -- amplitude máxima do tremor (studs)
	SHAKE_FREQ         = 9.5,   -- frequência do ruído
	FOV_EXTRA          = 26,    -- quantos graus o FOV pode aumentar
	BLUR_MAX           = 11,    -- desfoque máximo

	-------------------------------------------------------------------------- cores
	COR_ROXO           = Color3.fromRGB(150,  60, 255),
	COR_AZUL           = Color3.fromRGB( 55, 140, 255),
	COR_CIANO          = Color3.fromRGB(140, 225, 255),
	COR_QUENTE         = Color3.fromRGB(235, 205, 255), -- objetos "aquecendo"

	--------------------------------------------------------------------------- sons
	-- Sons internos do cliente (sempre existem, mesmo offline). Troque pelos seus
	-- IDs quando quiser: "rbxassetid://SEU_ID".
	SOM_LOOP           = "rbxasset://sounds/action_falling.mp3",
	SOM_SURGIMENTO     = "rbxasset://sounds/bass.mp3",
	SOM_ABSORCAO       = "rbxasset://sounds/electronicpingshort.wav",
	SOM_ONDA           = "rbxasset://sounds/bass.mp3",
	SOM_COLAPSO        = "rbxasset://sounds/hit.wav",
	VOLUME_MASTER      = 1.0,

	------------------------------------------------------------------------ extras
	POS_PROCESSAMENTO  = true,  -- criar Blur/ColorCorrection/Bloom/DOF
	JATOS              = true,  -- jatos relativísticos nos polos
	QUALIDADE_AUTO     = true,  -- reduz detalhes em dispositivos touch
	RESTAURAR_OBJETOS  = true,  -- devolve a aparência original ao terminar
	DEBUG              = false, -- prints de diagnóstico
}

-- Detecção simples de plataforma (usada para qualidade e para a UI).
local EH_TOUCH   = UserInputService.TouchEnabled
local EH_TECLADO = UserInputService.KeyboardEnabled
local QUALIDADE  = (CONFIG.QUALIDADE_AUTO and EH_TOUCH and not EH_TECLADO) and 0.6 or 1.0

--==============================================================================
-- 03. UTILITÁRIOS MATEMÁTICOS E DE INSTÂNCIAS
--==============================================================================

local rnd = Random.new(os.clock() * 1000 % 2147483647)

--- Cria uma instância aplicando uma tabela de propriedades (código enxuto).
local function novo(classe, props, pai)
	local inst = Instance.new(classe)
	if props then
		for chave, valor in pairs(props) do
			inst[chave] = valor
		end
	end
	if pai then inst.Parent = pai end
	return inst
end

--- Interpolação linear.
local function lerp(a, b, t)
	return a + (b - a) * t
end

--- Smoothstep: acelera e desacelera (base das animações suaves).
local function suavizar(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

--- Ease-out cúbico (bom para crescimento).
local function easeOut3(t)
	t = math.clamp(t, 0, 1)
	local inv = 1 - t
	return 1 - inv * inv * inv
end

--- Ease-in quártico (bom para implosão).
local function easeIn4(t)
	t = math.clamp(t, 0, 1)
	return t * t * t * t
end

--- Suavização exponencial INDEPENDENTE de framerate (nunca "estoura" em lag).
local function aproximar(atual, alvo, velocidade, dt)
	return atual + (alvo - atual) * (1 - math.exp(-velocidade * dt))
end

--- Vetor unitário aleatório (eixos de rotação dos objetos sugados).
local function eixoAleatorio()
	return Vector3.new(rnd:NextNumber(-1, 1), rnd:NextNumber(-1, 1), rnd:NextNumber(-1, 1)).Unit
end

--- Sequências reutilizáveis (evita alocar NumberSequence/ColorSequence por frame).
local SEQ_TRANSP_BEAM = {}
for i = 0, 10 do
	local v = i / 10
	SEQ_TRANSP_BEAM[i] = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, math.clamp(v * 0.8, 0, 1)),
		NumberSequenceKeypoint.new(0.5, math.clamp(v, 0, 1)),
		NumberSequenceKeypoint.new(1.0, math.clamp(v * 0.5 + 0.15, 0, 1)),
	})
end

local GRAD_ENERGIA = ColorSequence.new({
	ColorSequenceKeypoint.new(0.0, CONFIG.COR_CIANO),
	ColorSequenceKeypoint.new(0.5, CONFIG.COR_ROXO),
	ColorSequenceKeypoint.new(1.0, CONFIG.COR_AZUL),
})

local function log(...)
	if CONFIG.DEBUG then print("[BuracoNegro]", ...) end
end

--==============================================================================
-- 04. ESTADO GLOBAL DO EFEITO
--==============================================================================

local rig          -- tabela com todas as instâncias visuais (construída 1x)
local fx           -- tabela com os efeitos de pós-processamento
local gui          -- interface mobile
local somPool      -- pool de sons de absorção

local estado = {
	ativo        = false,
	fase         = "inativo",     -- crescendo | estavel | colapso | desvanecer
	tempo        = 0,             -- tempo desde a ativação
	tColapso     = 0,
	tSaida       = 0,
	progresso    = 0,             -- 0..1 (crescimento)
	progSuave    = 0,             -- versão amaciada de progresso
	escala       = 0,             -- escala visual atual
	intensidade  = 0,             -- 0..1 força geral dos efeitos (som, bloom...)
	centro       = Vector3.zero,
	discoCF      = CFrame.new(),  -- centro + inclinação (define o plano do disco)
	raioNucleo   = 0,
	raioDisco    = 0,
	objetos      = {},            -- lista de objetos capturados
	capturados   = {},            -- [Part] = true (evita duplicar)
	acumFisica   = 0,             -- acumulador do passo fixo
	acumScan     = 0,
	acumOnda     = 0,
	consumidos   = 0,
	kick         = 0,             -- impulso extra de camera shake
	fovOffset    = 0,
	fovBase      = 70,
	blurAtual    = 0,
	flash        = 0,             -- clarão branco (colapso/absorções)
	cooldownAte  = 0,
	conexaoLoop  = nil,
	cameraLigada = false,
}

--==============================================================================
-- 05. PÓS-PROCESSAMENTO (Blur / ColorCorrection / Bloom / DepthOfField)
--==============================================================================

--- Cria os efeitos uma única vez, desligados. Eles vivem em Lighting, mas foram
--- criados pelo cliente — portanto são locais e não afetam outros jogadores.
local function criarPosProcessamento()
	if not CONFIG.POS_PROCESSAMENTO or fx then return end
	fx = {}
	fx.blur = novo("BlurEffect", {
		Name = "BN_Blur", Size = 0, Enabled = false,
	}, Lighting)
	fx.cc = novo("ColorCorrectionEffect", {
		Name = "BN_ColorCorrection",
		Brightness = 0, Contrast = 0, Saturation = 0,
		TintColor = Color3.new(1, 1, 1), Enabled = false,
	}, Lighting)
	fx.bloom = novo("BloomEffect", {
		Name = "BN_Bloom", Intensity = 0, Size = 24, Threshold = 1.0, Enabled = false,
	}, Lighting)
	fx.dof = novo("DepthOfFieldEffect", {
		Name = "BN_DOF",
		FarIntensity = 0, FocusDistance = 20, InFocusRadius = 22, NearIntensity = 0,
		Enabled = false,
	}, Lighting)
end

local function ligarPosProcessamento(ligar)
	if not fx then return end
	for _, efeito in pairs(fx) do
		efeito.Enabled = ligar
	end
end

--- Atualiza o pós-processamento conforme intensidade e proximidade do jogador.
local function atualizarPosProcessamento(proximidade, dt)
	if not fx then return end
	local i = estado.intensidade
	local p = proximidade

	-- Desfoque: só perto do buraco negro, com suavização temporal.
	local alvoBlur = CONFIG.BLUR_MAX * (p * p) * i + estado.flash * 6
	estado.blurAtual = aproximar(estado.blurAtual, alvoBlur, 7, dt)
	fx.blur.Size = estado.blurAtual

	-- Correção de cor: mundo mais contrastado, dessaturado e arroxeado.
	fx.cc.Contrast   = aproximar(fx.cc.Contrast,   0.06 + 0.26 * i * (0.4 + p), 5, dt)
	fx.cc.Saturation = aproximar(fx.cc.Saturation, -0.10 * i + 0.30 * i * p,    5, dt)
	fx.cc.Brightness = aproximar(fx.cc.Brightness, -0.045 * i * p + estado.flash * 0.55, 9, dt)
	fx.cc.TintColor  = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(196, 176, 255), 0.55 * i * (0.35 + p))

	-- Bloom: o brilho roxo/azul "sangra" na tela conforme cresce.
	fx.bloom.Intensity = aproximar(fx.bloom.Intensity, 0.35 + 1.25 * i + estado.flash * 1.5, 6, dt)
	fx.bloom.Size      = lerp(24, 56, i)
	fx.bloom.Threshold = lerp(1.05, 0.72, i)

	-- Profundidade de campo: foca o buraco negro e desfoca o resto.
	fx.dof.FarIntensity   = aproximar(fx.dof.FarIntensity, 0.16 * i, 5, dt)
	fx.dof.NearIntensity  = aproximar(fx.dof.NearIntensity, 0.28 * i * p, 5, dt)
	fx.dof.FocusDistance  = 12
	fx.dof.InFocusRadius  = lerp(60, 18, i * p)
end

--- Zera tudo (usado ao encerrar).
local function resetarPosProcessamento()
	if not fx then return end
	fx.blur.Size = 0
	fx.cc.Brightness, fx.cc.Contrast, fx.cc.Saturation = 0, 0, 0
	fx.cc.TintColor = Color3.new(1, 1, 1)
	fx.bloom.Intensity = 0
	fx.dof.FarIntensity, fx.dof.NearIntensity = 0, 0
	estado.blurAtual = 0
	ligarPosProcessamento(false)
end

--==============================================================================
-- 06. ÁUDIO — sons 3D que crescem com o buraco negro
--==============================================================================

local function criarSom(id, props, pai)
	local ok, som = pcall(function()
		return novo("Sound", props, pai)
	end)
	if not ok or not som then return nil end
	som.SoundId = id
	som.RollOffMode        = Enum.RollOffMode.InverseTapered
	som.RollOffMinDistance = 8
	som.RollOffMaxDistance = 260
	return som
end

local function tocar(som, volume, velocidade)
	if not som then return end
	som.Volume = (volume or 1) * CONFIG.VOLUME_MASTER
	if velocidade then som.PlaybackSpeed = velocidade end
	som.TimePosition = 0
	som:Play()
end

--- Toca um "ping" de absorção usando um pool (evita criar Sounds em runtime).
local indiceSom = 0
local function tocarAbsorcao()
	if not somPool then return end
	indiceSom = (indiceSom % #somPool) + 1
	local som = somPool[indiceSom]
	tocar(som, 0.35 + 0.35 * estado.intensidade, rnd:NextNumber(0.75, 1.5))
end

--==============================================================================
-- 07. CONSTRUÇÃO DO RIG VISUAL (executada apenas na primeira ativação)
--==============================================================================

--- Cria um anel de energia feito de segmentos (annulus) centrado na ORIGEM.
--- Devolve um Model: rotacionamos com PivotTo e redimensionamos com ScaleTo,
--- ou seja, 1 chamada por frame em vez de dezenas.
local RAIO_BASE_ANEL = 4 -- raio de construção; a escala final é raio/RAIO_BASE_ANEL
local function construirAnel(cfg, pai)
	local modelo = novo("Model", { Name = cfg.nome or "Anel" })
	local total  = math.max(6, math.floor(cfg.segmentos * QUALIDADE))

	for i = 1, total do
		local ang   = (i - 1) / total * math.pi * 2
		local dir   = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local pos   = dir * RAIO_BASE_ANEL
		local arco  = (2 * math.pi * RAIO_BASE_ANEL / total) * (cfg.preenchimento or 0.85)
		local mistura = 0.5 + 0.5 * math.sin(ang * (cfg.ondasCor or 2))
		novo("Part", {
			Name         = "Seg",
			Size         = Vector3.new(arco, cfg.altura, cfg.espessura),
			-- X = tangente (comprimento do arco) | Y = altura | Z = radial
			CFrame       = CFrame.lookAt(pos, pos + dir),
			Anchored     = true,
			CanCollide   = false,
			CanQuery     = false,   -- não aparece nas nossas próprias varreduras
			CanTouch     = false,
			CastShadow   = false,
			Material     = Enum.Material.Neon,
			Color        = cfg.corA:Lerp(cfg.corB, mistura),
			Transparency = cfg.transparencia + rnd:NextNumber(-0.06, 0.06),
			TopSurface   = Enum.SurfaceType.Smooth,
			BottomSurface= Enum.SurfaceType.Smooth,
		}, modelo)
	end

	modelo.WorldPivot = CFrame.new() -- pivô na origem: PivotTo posiciona/rotaciona
	modelo.Parent = pai
	return modelo
end

local function construirRig()
	if rig then return rig end
	rig = {}

	local raiz = novo("Folder", { Name = "BuracoNegroFX_Local" })
	rig.raiz = raiz

	----------------------------------------------------------------- horizonte de eventos
	rig.nucleo = novo("Part", {
		Name = "Nucleo", Shape = Enum.PartType.Ball,
		Size = Vector3.new(2, 2, 2),
		Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
		CastShadow = false,
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.new(0, 0, 0), Reflectance = 0,
		TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth,
	}, raiz)

	-- Anel de fótons: brilho fininho colado no horizonte.
	rig.halo = novo("Part", {
		Name = "Halo", Shape = Enum.PartType.Ball,
		Size = Vector3.new(2.35, 2.35, 2.35),
		Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
		CastShadow = false, Material = Enum.Material.Neon,
		Color = CONFIG.COR_ROXO, Transparency = 0.55,
	}, raiz)

	-- Lente gravitacional: vidro = refração real do cenário atrás dele.
	rig.lente = novo("Part", {
		Name = "LenteGravitacional", Shape = Enum.PartType.Ball,
		Size = Vector3.new(6, 6, 6),
		Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
		CastShadow = false, Material = Enum.Material.Glass,
		Color = Color3.fromRGB(30, 20, 45), Transparency = 0.82, Reflectance = 0.05,
	}, raiz)

	-- Camada de distorção pulsante (ForceField dá um fresnel bonito).
	rig.distorcao = novo("Part", {
		Name = "Distorcao", Shape = Enum.PartType.Ball,
		Size = Vector3.new(8, 8, 8),
		Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
		CastShadow = false, Material = Enum.Material.ForceField,
		Color = CONFIG.COR_AZUL, Transparency = 0.55,
	}, raiz)

	-- Luz do buraco negro (1 única luz — barato e suficiente).
	rig.luz = novo("PointLight", {
		Name = "Luz", Color = CONFIG.COR_ROXO, Brightness = 0, Range = 30, Shadows = false,
	}, rig.nucleo)

	-------------------------------------------------------------------- disco de acreção
	rig.discos = {}
	local defAneis = {
		{ nome="Interno", segmentos=26, raioRel=0.40, altura=0.42, espessura=1.9, vel= 3.1, transparencia=0.06, corA=CONFIG.COR_CIANO, corB=CONFIG.COR_ROXO, preenchimento=0.94 },
		{ nome="Medio",   segmentos=30, raioRel=0.64, altura=0.32, espessura=1.6, vel= 2.0, transparencia=0.14, corA=CONFIG.COR_ROXO,  corB=CONFIG.COR_AZUL, preenchimento=0.88 },
		{ nome="Externo", segmentos=34, raioRel=1.00, altura=0.24, espessura=1.3, vel= 1.3, transparencia=0.26, corA=CONFIG.COR_AZUL,  corB=CONFIG.COR_ROXO, preenchimento=0.82 },
		{ nome="Bruma",   segmentos=36, raioRel=1.34, altura=0.16, espessura=0.8, vel=-0.8, transparencia=0.52, corA=CONFIG.COR_AZUL,  corB=CONFIG.COR_CIANO,preenchimento=0.6  },
	}
	for indice, cfg in ipairs(defAneis) do
		-- Em dispositivos fracos, descartamos a camada mais externa (a menos notada).
		if QUALIDADE < 1 and indice == #defAneis then break end
		local modelo = construirAnel(cfg, raiz)
		table.insert(rig.discos, {
			modelo = modelo,
			raioRel = cfg.raioRel,
			vel = cfg.vel,
			angulo = rnd:NextNumber(0, math.pi * 2),
			escalaAplicada = -1,
		})
	end

	----------------------------------------------------------------- partículas orbitando
	rig.orbitadores = {}
	local totalOrb = math.floor(14 * QUALIDADE)
	for i = 1, totalOrb do
		local cor = (i % 2 == 0) and CONFIG.COR_ROXO or CONFIG.COR_CIANO
		local bola = novo("Part", {
			Name = "Orbitador", Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.32, 0.32, 0.32),
			Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
			CastShadow = false, Material = Enum.Material.Neon, Color = cor,
		}, raiz)
		-- Trilha luminosa: dá a sensação de altíssima velocidade orbital.
		local a0 = novo("Attachment", { Name = "A0", Position = Vector3.new(0,  0.16, 0) }, bola)
		local a1 = novo("Attachment", { Name = "A1", Position = Vector3.new(0, -0.16, 0) }, bola)
		novo("Trail", {
			Attachment0 = a0, Attachment1 = a1,
			Lifetime = 0.42, MinLength = 0.05, FaceCamera = true,
			LightEmission = 1, LightInfluence = 0,
			Color = ColorSequence.new(cor, CONFIG.COR_AZUL),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.15),
				NumberSequenceKeypoint.new(1, 1),
			}),
			WidthScale = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}, bola)

		table.insert(rig.orbitadores, {
			parte = bola,
			raioRel = rnd:NextNumber(0.30, 1.15),
			vel = rnd:NextNumber(1.6, 4.2) * (rnd:NextNumber() > 0.15 and 1 or -1),
			fase = rnd:NextNumber(0, math.pi * 2),
			plano = CFrame.Angles(
				math.rad(rnd:NextNumber(-38, 38)),
				rnd:NextNumber(0, math.pi * 2),
				math.rad(rnd:NextNumber(-24, 24))
			),
			ondulacao = rnd:NextNumber(0.03, 0.13),
		})
	end

	--------------------------------------------------------- emissores: matéria sendo sugada
	-- Truque: cada "alimentador" é um Attachment na borda do disco, virado PARA o
	-- centro. O emissor lança partículas na direção Front (o -Z do Attachment),
	-- então elas viajam para dentro. Giramos o Attachment => sucção por todos os lados.
	rig.alimentadores = {}
	local totalAlim = math.max(2, math.floor(4 * QUALIDADE))
	for i = 1, totalAlim do
		local att = novo("Attachment", { Name = "Alimentador" .. i }, rig.nucleo)
		local emissor = novo("ParticleEmitter", {
			Name = "Sugado",
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Rate = 26 * QUALIDADE,
			Lifetime = NumberRange.new(0.45, 0.8),
			Speed = NumberRange.new(20, 30),
			SpreadAngle = Vector2.new(9, 9),
			Drag = 0.35,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-220, 220),
			LightEmission = 1, LightInfluence = 0,
			EmissionDirection = Enum.NormalId.Front,
			Color = GRAD_ENERGIA,
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.85),
				NumberSequenceKeypoint.new(0.7, 0.45),
				NumberSequenceKeypoint.new(1, 0),
			}),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.15, 0.1),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Enabled = false,
		}, att)
		table.insert(rig.alimentadores, {
			att = att, emissor = emissor,
			raioRel = rnd:NextNumber(1.1, 1.9),
			vel = rnd:NextNumber(0.5, 1.4) * (i % 2 == 0 and -1 or 1),
			fase = (i - 1) / totalAlim * math.pi * 2,
		})
	end

	-------------------------------------------------------------- poeira do disco + explosão
	rig.attCentro = novo("Attachment", { Name = "Centro" }, rig.nucleo)

	rig.poeira = novo("ParticleEmitter", {
		Name = "PoeiraDisco",
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Rate = 34 * QUALIDADE,
		Lifetime = NumberRange.new(0.7, 1.4),
		Speed = NumberRange.new(0, 2),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
		LightEmission = 0.85, LightInfluence = 0,
		Color = ColorSequence.new(CONFIG.COR_ROXO, CONFIG.COR_AZUL),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.2),
			NumberSequenceKeypoint.new(1, 4.5),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 0.72),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Enabled = false,
	}, rig.attCentro)

	-- Attachment reposicionável para as explosões de absorção.
	rig.attExplosao = novo("Attachment", { Name = "Explosao" }, rig.nucleo)
	rig.faiscas = novo("ParticleEmitter", {
		Name = "Faiscas",
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Rate = 0,
		Lifetime = NumberRange.new(0.32, 0.7),
		Speed = NumberRange.new(18, 46),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 3.5,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-400, 400),
		LightEmission = 1, LightInfluence = 0,
		Color = ColorSequence.new(Color3.new(1,1,1), CONFIG.COR_ROXO),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.1),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Enabled = false,
	}, rig.attExplosao)
	rig.fumaca = novo("ParticleEmitter", {
		Name = "FumacaExplosao",
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Rate = 0,
		Lifetime = NumberRange.new(0.4, 0.85),
		Speed = NumberRange.new(3, 12),
		SpreadAngle = Vector2.new(180, 180),
		LightEmission = 0.8, LightInfluence = 0,
		Color = ColorSequence.new(CONFIG.COR_AZUL, CONFIG.COR_ROXO),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.8),
			NumberSequenceKeypoint.new(1, 3.6),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Enabled = false,
	}, rig.attExplosao)

	------------------------------------------------------------- linhas de energia (Beams)
	rig.attNucleo = novo("Attachment", { Name = "AncoraBeam" }, rig.nucleo)
	rig.linhas = {}
	local totalLinhas = math.max(4, math.floor(CONFIG.MAX_LINHAS * QUALIDADE))
	for i = 1, totalLinhas do
		local att = novo("Attachment", { Name = "PontaBeam" .. i }, rig.nucleo)
		local beam = novo("Beam", {
			Name = "LinhaEnergia" .. i,
			Attachment0 = rig.attNucleo,
			Attachment1 = att,
			Width0 = 0.35, Width1 = 0.08,
			FaceCamera = true, Segments = 12,
			LightEmission = 1, LightInfluence = 0,
			Color = GRAD_ENERGIA,
			Transparency = SEQ_TRANSP_BEAM[4],
			Enabled = false,
		}, rig.nucleo)
		table.insert(rig.linhas, { beam = beam, att = att, objeto = nil })
	end

	----------------------------------------------------------------- ondas de choque (pool)
	rig.ondas = {}
	for i = 1, 3 do
		local modelo = construirAnel({
			nome = "Onda" .. i, segmentos = 30, altura = 0.5, espessura = 1.1,
			transparencia = 0.15, corA = CONFIG.COR_CIANO, corB = CONFIG.COR_ROXO,
			preenchimento = 0.9, ondasCor = 3,
		}, raiz)
		modelo.Parent = nil -- fica fora de cena até ser disparada
		local segs = {}
		for _, p in ipairs(modelo:GetChildren()) do
			if p:IsA("BasePart") then table.insert(segs, p) end
		end
		table.insert(rig.ondas, { modelo = modelo, segs = segs, ativa = false, t = 0, giro = 0 })
	end

	---------------------------------------------------------------- jatos relativísticos
	if CONFIG.JATOS then
		rig.jatos = {}
		for i = 1, 2 do
			local att = novo("Attachment", { Name = "PontaJato" .. i }, rig.nucleo)
			local beam = novo("Beam", {
				Name = "Jato" .. i,
				Attachment0 = rig.attNucleo, Attachment1 = att,
				Width0 = 1.6, Width1 = 0.15,
				FaceCamera = true, Segments = 8,
				LightEmission = 1, LightInfluence = 0,
				Color = ColorSequence.new(Color3.new(1,1,1), CONFIG.COR_AZUL),
				Transparency = SEQ_TRANSP_BEAM[5],
				Enabled = false,
			}, rig.nucleo)
			table.insert(rig.jatos, { beam = beam, att = att, sinal = (i == 1) and 1 or -1 })
		end
	end

	--------------------------------------------------------------------------- sons
	rig.somLoop = criarSom(CONFIG.SOM_LOOP, {
		Name = "Rumor", Looped = true, Volume = 0, PlaybackSpeed = 0.32,
	}, rig.nucleo)
	rig.somSurgimento = criarSom(CONFIG.SOM_SURGIMENTO, { Name = "Surgimento", Volume = 0 }, rig.nucleo)
	rig.somOnda       = criarSom(CONFIG.SOM_ONDA,       { Name = "Onda",       Volume = 0 }, rig.nucleo)
	rig.somColapso    = criarSom(CONFIG.SOM_COLAPSO,    { Name = "Colapso",    Volume = 0 }, rig.nucleo)

	somPool = {}
	for i = 1, 4 do
		local s = criarSom(CONFIG.SOM_ABSORCAO, { Name = "Absorcao" .. i, Volume = 0 }, rig.nucleo)
		if s then table.insert(somPool, s) end
	end

	log("rig construído com qualidade", QUALIDADE)
	return rig
end

--==============================================================================
-- 08. INTERFACE MOBILE (botão na tela)
--==============================================================================

local acionar -- declaração antecipada (definida na seção 14)

local function construirGui()
	if gui then return gui end
	if not (EH_TOUCH or CONFIG.BOTAO_SEMPRE) then return nil end

	gui = {}
	local tela = novo("ScreenGui", {
		Name = "BuracoNegroGui",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, jogador:WaitForChild("PlayerGui"))
	gui.tela = tela

	local botao = novo("TextButton", {
		Name = "BotaoBuracoNegro",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -28, 1, -110),
		Size = UDim2.new(0, 92, 0, 92),
		BackgroundColor3 = Color3.fromRGB(24, 12, 44),
		BackgroundTransparency = 0.1,
		AutoButtonColor = false,
		Text = "",
		BorderSizePixel = 0,
	}, tela)
	gui.botao = botao

	novo("UICorner", { CornerRadius = UDim.new(1, 0) }, botao)
	novo("UIGradient", {
		Color = ColorSequence.new(CONFIG.COR_ROXO, CONFIG.COR_AZUL),
		Rotation = 45,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 0.05),
		}),
	}, botao)
	novo("UIStroke", {
		Color = CONFIG.COR_CIANO, Thickness = 2, Transparency = 0.25,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, botao)

	-- "Núcleo" preto decorativo no meio do botão.
	local nucleoUI = novo("Frame", {
		Name = "Nucleo",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.46, 0.46),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
	}, botao)
	novo("UICorner", { CornerRadius = UDim.new(1, 0) }, nucleoUI)
	gui.nucleoUI = nucleoUI

	local rotulo = novo("TextLabel", {
		Name = "Rotulo",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 4),
		Size = UDim2.new(1.6, 0, 0, 16),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = EH_TECLADO and "BURACO NEGRO  [Q]" or "BURACO NEGRO",
		TextSize = 12,
		TextColor3 = CONFIG.COR_CIANO,
		TextStrokeTransparency = 0.5,
	}, botao)
	gui.rotulo = rotulo

	-- Pulsação sutil quando disponível (Tween em loop = custo praticamente zero).
	local pulso = TweenService:Create(
		nucleoUI,
		TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Size = UDim2.fromScale(0.56, 0.56) }
	)
	pulso:Play()

	botao.Activated:Connect(function()
		-- Feedback tátil visual do toque.
		TweenService:Create(botao, TweenInfo.new(0.09), { Size = UDim2.new(0, 82, 0, 82) }):Play()
		task.delay(0.1, function()
			if botao.Parent then
				TweenService:Create(botao, TweenInfo.new(0.14), { Size = UDim2.new(0, 92, 0, 92) }):Play()
			end
		end)
		if acionar then acionar() end
	end)

	return gui
end

--- Reflete cooldown/atividade no botão.
local function atualizarGui()
	if not gui or not gui.botao then return end
	local emEspera = os.clock() < estado.cooldownAte
	gui.botao.BackgroundTransparency = emEspera and 0.62 or 0.10
	gui.rotulo.TextTransparency = emEspera and 0.5 or 0
	gui.rotulo.Text = emEspera and "RECARREGANDO..."
		or (EH_TECLADO and "BURACO NEGRO  [Q]" or "BURACO NEGRO")
end

--==============================================================================
-- 09. CAPTURA DE OBJETOS (clonagem local + ocultação da original)
--==============================================================================

-- Classes que podem permanecer dentro do clone (apenas aparência).
local FILHOS_PERMITIDOS = {
	Decal = true, Texture = true, SpecialMesh = true, BlockMesh = true,
	CylinderMesh = true, SurfaceAppearance = true,
}

local memoHumanoide = {} -- cache: [Model] = true/false (é personagem?)

local function pertenceAPersonagem(parte)
	local modelo = parte:FindFirstAncestorOfClass("Model")
	while modelo do
		local memo = memoHumanoide[modelo]
		if memo == nil then
			memo = modelo:FindFirstChildOfClass("Humanoid") ~= nil
			memoHumanoide[modelo] = memo
		end
		if memo then return true end
		modelo = modelo:FindFirstAncestorOfClass("Model")
	end
	return false
end

--- Decide se uma Part pode ser sugada.
local function elegivel(parte)
	if not parte:IsA("BasePart") then return false end
	if parte.ClassName == "Terrain" then return false end
	if estado.capturados[parte] then return false end
	if parte.Transparency >= 1 then return false end
	if not CONFIG.CAPTURAR_ANCORADOS and parte.Anchored then return false end
	if parte:GetAttribute(CONFIG.TAG_IGNORAR) == true then return false end

	local tam = parte.Size
	local maxEixo = math.max(tam.X, tam.Y, tam.Z)
	if maxEixo > CONFIG.TAMANHO_MAX_EIXO then return false end -- paredes, baseplate...
	if pertenceAPersonagem(parte) then return false end
	return true
end

--- Cria o clone visual e esconde a original SOMENTE para este cliente.
local function capturar(parte)
	local ok, clone = pcall(function() return parte:Clone() end)
	if not ok or not clone then
		-- Ex.: Archivable = false. Marca como "visto" para não tentar de novo.
		estado.capturados[parte] = true
		return
	end

	-- Remove tudo que não seja aparência (scripts, constraints, sons, emissores...).
	for _, filho in ipairs(clone:GetDescendants()) do
		if not FILHOS_PERMITIDOS[filho.ClassName] then
			pcall(function() filho:Destroy() end)
		end
	end

	clone.Anchored   = true
	clone.CanCollide = false
	clone.CanQuery   = false
	clone.CanTouch   = false
	clone.CastShadow = false
	clone.Massless   = true
	clone.Name       = "Capturado"
	clone.Parent     = rig.raiz

	-- Esconde a original apenas localmente (não replica, não altera o jogo).
	parte.LocalTransparencyModifier = 1

	-- Coordenadas polares no PLANO DO DISCO (assim os objetos "achatam" no disco).
	local relativo = estado.discoCF:PointToObjectSpace(parte.Position)
	local raio     = math.max(math.sqrt(relativo.X ^ 2 + relativo.Z ^ 2), 1.5)
	local angulo   = math.atan2(relativo.Z, relativo.X)

	-- Resistência por massa: objetos maiores/pesados resistem mais.
	local massa = math.max(parte.Mass, 0.05)
	local resistencia = math.clamp(
		(massa / CONFIG.MASSA_REF) ^ 0.42,
		CONFIG.RESISTENCIA_MIN,
		CONFIG.RESISTENCIA_MAX
	)

	local obj = {
		original    = parte,
		clone       = clone,
		raio        = raio,
		angulo      = angulo,
		altura      = relativo.Y,
		velRadial   = 0,
		resistencia = resistencia,
		tempo       = 0,
		atraso      = CONFIG.ATRASO_ORBITA * rnd:NextNumber(0.7, 1.7),
		rotacao     = CFrame.new(),
		eixo        = eixoAleatorio(),
		velSpin     = rnd:NextNumber(1.2, 4.5),
		tamanhoBase = clone.Size,
		corBase     = clone.Color,
		virouNeon   = false,
		linha       = nil,
	}

	estado.capturados[parte] = true
	table.insert(estado.objetos, obj)
end

--- Varredura espacial throttled: pega apenas o que está no raio de influência.
local paramsOverlap = OverlapParams.new()
paramsOverlap.FilterType = Enum.RaycastFilterType.Exclude
paramsOverlap.RespectCanCollide = false
paramsOverlap.MaxParts = 90

local function varrer()
	if #estado.objetos >= CONFIG.MAX_OBJETOS then return end

	local ignorar = { rig.raiz }
	local personagem = jogador.Character
	if personagem then table.insert(ignorar, personagem) end
	paramsOverlap.FilterDescendantsInstances = ignorar

	local raio = CONFIG.RAIO_INFLUENCIA * (0.45 + 0.55 * estado.progresso)
	local achados = workspace:GetPartBoundsInRadius(estado.centro, raio, paramsOverlap)

	for _, parte in ipairs(achados) do
		if #estado.objetos >= CONFIG.MAX_OBJETOS then break end
		if elegivel(parte) then
			capturar(parte)
		end
	end
end

--- Devolve a Part original ao estado visual normal.
local function restaurarOriginal(obj)
	local parte = obj.original
	estado.capturados[parte] = nil
	if CONFIG.RESTAURAR_OBJETOS and parte and parte.Parent then
		pcall(function() parte.LocalTransparencyModifier = 0 end)
	end
end

--==============================================================================
-- 10. EXPLOSÕES / ONDAS DE CHOQUE
--==============================================================================

--- Explosão de partículas na posição informada (usa emissores pooled).
local function explodirEm(posicao, forca)
	if not rig then return end
	rig.attExplosao.WorldPosition = posicao
	rig.faiscas:Emit(math.floor(16 + 26 * forca * QUALIDADE))
	rig.fumaca:Emit(math.floor(5 + 9 * forca * QUALIDADE))
	estado.kick = math.min(estado.kick + 0.42 * forca, 2.4)
	estado.flash = math.min(estado.flash + 0.10 * forca, 0.5)
	tocarAbsorcao()
end

--- Dispara uma onda de choque (pega a primeira livre do pool).
local function dispararOnda()
	if not rig then return end
	for _, onda in ipairs(rig.ondas) do
		if not onda.ativa then
			onda.ativa = true
			onda.t = 0
			onda.giro = rnd:NextNumber(0, math.pi * 2)
			onda.modelo.Parent = rig.raiz
			tocar(rig.somOnda, 0.32 * estado.intensidade, 0.42)
			estado.kick = math.min(estado.kick + 0.30, 2.4)
			estado.fovOffset = estado.fovOffset + 2.4
			return
		end
	end
end

--- Anima todas as ondas ativas (expansão + fade).
local function atualizarOndas(dt)
	for _, onda in ipairs(rig.ondas) do
		if onda.ativa then
			onda.t = onda.t + dt
			local t = onda.t / CONFIG.DURACAO_ONDA
			if t >= 1 then
				onda.ativa = false
				onda.modelo.Parent = nil
			else
				local raio = lerp(estado.raioNucleo * 1.2,
					estado.raioDisco * CONFIG.RAIO_ONDA, easeOut3(t))
				onda.modelo:PivotTo(estado.discoCF * CFrame.Angles(0, onda.giro + t * 0.9, 0))
				onda.modelo:ScaleTo(math.max(raio / RAIO_BASE_ANEL, 0.05))
				-- Fade: começa nítida e desaparece nas bordas.
				local alpha = 1 - suavizar(t)
				for _, seg in ipairs(onda.segs) do
					seg.Transparency = 1 - alpha * 0.9
				end
			end
		end
	end
end

--==============================================================================
-- 11. SIMULAÇÃO ORBITAL (passo fixo de 1/60 — independente de framerate)
--==============================================================================

local PASSO_FIXO = 1 / 60

--- Converte coordenadas polares do plano do disco para posição no mundo.
local function posicaoOrbital(raio, angulo, altura)
	return estado.discoCF * Vector3.new(math.cos(angulo) * raio, altura, math.sin(angulo) * raio)
end

local function passoFisica(dt)
	local forcaAtual = CONFIG.FORCA * lerp(CONFIG.FORCA_MIN, 1, estado.progSuave)
	-- Durante a fase estável a força continua subindo devagar (sensação crescente).
	if estado.fase == "estavel" then
		forcaAtual = forcaAtual * (1 + math.min((estado.tempo - CONFIG.TEMPO_CRESCIMENTO) * 0.06, 0.9))
	end

	local raioConsumo = math.max(estado.raioNucleo * 0.85, 0.6)

	-- Iteramos de trás para frente: assim podemos remover itens com segurança.
	for i = #estado.objetos, 1, -1 do
		local obj = estado.objetos[i]
		local clone = obj.clone

		if not clone or not clone.Parent then
			-- Clone perdido: limpa a entrada.
			restaurarOriginal(obj)
			table.remove(estado.objetos, i)
		else
			obj.tempo = obj.tempo + dt
			local dist = math.max(obj.raio, 0.35)

			-------------------------------------------------- 1) fase de órbita e queda
			-- rampa = 0 -> só orbita | rampa = 1 -> gravidade total.
			local rampa = suavizar(obj.tempo / obj.atraso)

			-- Aceleração gravitacional (lei do inverso do quadrado, amaciada),
			-- dividida pela resistência (massa) do objeto.
			local grav = (forcaAtual / (dist * dist + 6)) / obj.resistencia
			obj.velRadial = math.min(obj.velRadial + grav * rampa * dt, CONFIG.VEL_RADIAL_MAX)
			obj.raio = obj.raio - obj.velRadial * dt

			-------------------------------------------------- 2) órbita mais rápida perto
			-- ω ∝ 1 / raio^0.78  => quanto mais perto, MUITO mais rápido.
			local omega = (CONFIG.VEL_ORBITA / (dist ^ 0.78))
				* (0.45 + 0.55 * estado.progSuave)
				/ (obj.resistencia ^ 0.35)
			obj.angulo = obj.angulo + omega * dt

			-------------------------------------------------- 3) achatamento no disco
			obj.altura = aproximar(obj.altura, 0, CONFIG.ACHATAMENTO, dt)

			-------------------------------------------------- 4) consumo no centro
			if obj.raio <= raioConsumo then
				local pos = posicaoOrbital(obj.raio, obj.angulo, obj.altura)
				explodirEm(pos, math.clamp(clone.Size.Magnitude / 6, 0.5, 1.8))
				if obj.linha then
					obj.linha.objeto = nil
					obj.linha.beam.Enabled = false
					obj.linha.att.Parent = rig.nucleo
					obj.linha = nil
				end
				clone:Destroy()
				restaurarOriginal(obj)
				table.remove(estado.objetos, i)
				estado.consumidos = estado.consumidos + 1
			else
				-------------------------------------------- 5) posição / rotação / brilho
				local pos = posicaoOrbital(obj.raio, obj.angulo, obj.altura)

				-- Giro próprio acelera conforme se aproxima (spaghettification "leve").
				local spin = obj.velSpin * (1 + 8 / dist)
				obj.rotacao = obj.rotacao * CFrame.fromAxisAngle(obj.eixo, spin * dt)
				clone.CFrame = CFrame.new(pos) * obj.rotacao

				-- Encolhe e "esquenta" ao chegar perto do horizonte.
				local prox = math.clamp(obj.raio / math.max(estado.raioNucleo * 3.2, 1), 0, 1)
				clone.Size = obj.tamanhoBase * lerp(0.42, 1, prox)
				clone.Color = obj.corBase:Lerp(CONFIG.COR_QUENTE, (1 - prox) * 0.9)
				if not obj.virouNeon and prox < 0.42 then
					obj.virouNeon = true
					clone.Material = Enum.Material.Neon
				end

				-- Reforça a ocultação da original (algumas rotinas do cliente resetam isso).
				local orig = obj.original
				if orig and orig.Parent then
					orig.LocalTransparencyModifier = 1
				end
			end
		end
	end
end

--- Distribui as linhas de energia entre os objetos mais próximos (roda no scan).
local function atualizarAtribuicaoLinhas()
	-- Ordena por proximidade (lista pequena: custo irrelevante).
	table.sort(estado.objetos, function(a, b) return a.raio < b.raio end)

	-- Passo 1: desfaz todos os vínculos (evita estados cruzados).
	for _, linha in ipairs(rig.linhas) do
		if linha.objeto then linha.objeto.linha = nil end
		linha.objeto = nil
	end

	-- Passo 2: liga cada beam a um dos N objetos MAIS PRÓXIMOS.
	for indice, linha in ipairs(rig.linhas) do
		local alvo = estado.objetos[indice]
		if alvo and alvo.clone and alvo.clone.Parent then
			linha.objeto = alvo
			alvo.linha = linha
			if linha.att.Parent ~= alvo.clone then
				linha.att.Parent = alvo.clone
				linha.att.Position = Vector3.zero
			end
			linha.beam.Enabled = true
		else
			linha.beam.Enabled = false
			if linha.att.Parent ~= rig.nucleo then
				linha.att.Parent = rig.nucleo
			end
		end
	end
end

--- Animação por frame das linhas (largura/curvatura/transparência).
local function atualizarLinhas()
	for _, linha in ipairs(rig.linhas) do
		local obj = linha.objeto
		if obj and obj.clone and obj.clone.Parent then
			local d = obj.raio
			local f = math.clamp(1 - d / CONFIG.RAIO_INFLUENCIA, 0, 1)
			linha.beam.Width0 = 0.12 + 0.55 * f * estado.escala
			linha.beam.Width1 = 0.05 + 0.22 * f
			-- Curvatura cria o arco em espiral (energia sendo torcida).
			linha.beam.CurveSize0 = d * 0.35
			linha.beam.CurveSize1 = -d * 0.25
			local passo = math.clamp(math.floor((1 - f) * 8) + 1, 0, 10)
			linha.beam.Transparency = SEQ_TRANSP_BEAM[passo]
		elseif linha.beam.Enabled then
			linha.beam.Enabled = false
		end
	end
end

--==============================================================================
-- 12. ANIMAÇÃO VISUAL DO BURACO NEGRO (rodada a cada frame)
--==============================================================================

local function atualizarVisual(dt)
	local t = os.clock()
	local escala = estado.escala
	estado.raioNucleo = CONFIG.RAIO_NUCLEO * escala
	estado.raioDisco  = CONFIG.RAIO_DISCO * escala

	--------------------------------------------------------------- núcleo e camadas
	local pulsoNucleo = 1 + math.sin(t * 3.1) * 0.02
	local d = estado.raioNucleo * 2

	rig.nucleo.CFrame = CFrame.new(estado.centro)
	rig.nucleo.Size = Vector3.new(d, d, d) * pulsoNucleo

	rig.halo.CFrame = rig.nucleo.CFrame
	rig.halo.Size = Vector3.new(d, d, d) * (1.16 + math.sin(t * 5.2) * 0.03)
	rig.halo.Transparency = lerp(0.75, 0.32, estado.intensidade)
	rig.halo.Color = CONFIG.COR_ROXO:Lerp(CONFIG.COR_CIANO, 0.5 + 0.5 * math.sin(t * 1.7))

	rig.lente.CFrame = rig.nucleo.CFrame
	rig.lente.Size = Vector3.new(d, d, d) * (2.5 + math.sin(t * 1.2) * 0.06)
	rig.lente.Transparency = lerp(0.95, 0.78, estado.intensidade)

	rig.distorcao.CFrame = CFrame.new(estado.centro) * CFrame.Angles(0, t * 0.6, 0)
	local dd = d * (3.5 + math.sin(t * 2.3) * 0.18)
	rig.distorcao.Size = Vector3.new(dd, dd, dd)
	rig.distorcao.Transparency = lerp(0.9, 0.55, estado.intensidade)

	rig.luz.Brightness = lerp(0, 4.2, estado.intensidade) + estado.flash * 8
	rig.luz.Range = lerp(12, 46, estado.intensidade)

	------------------------------------------------------------- disco de acreção
	for _, disco in ipairs(rig.discos) do
		-- Rotação diferencial: anéis internos giram mais rápido (Kepler estilizado).
		disco.angulo = disco.angulo + disco.vel * dt * (0.6 + 0.9 * estado.progSuave)
		local raio = estado.raioDisco * disco.raioRel
		disco.modelo:PivotTo(estado.discoCF * CFrame.Angles(0, disco.angulo, 0))
		-- ScaleTo só quando a escala mudou de forma perceptível (economia de CPU).
		local escalaAnel = math.max(raio / RAIO_BASE_ANEL, 0.05)
		if math.abs(escalaAnel - disco.escalaAplicada) > escalaAnel * 0.004 then
			disco.modelo:ScaleTo(escalaAnel)
			disco.escalaAplicada = escalaAnel
		end
	end

	--------------------------------------------------------- partículas orbitando
	for _, orb in ipairs(rig.orbitadores) do
		local raio = estado.raioDisco * orb.raioRel * (1 + math.sin(t * 1.3 + orb.fase) * 0.05)
		local ang  = orb.fase + t * orb.vel * (0.5 + 0.8 * estado.progSuave)
		local local3 = Vector3.new(
			math.cos(ang) * raio,
			math.sin(ang * 2 + orb.fase) * raio * orb.ondulacao,
			math.sin(ang) * raio
		)
		local pos = estado.discoCF * (orb.plano * local3)
		orb.parte.CFrame = CFrame.new(pos)
		orb.parte.Size = Vector3.one * lerp(0.12, 0.42, estado.escala)
	end

	------------------------------------------------------ matéria sendo sugada
	for _, alim in ipairs(rig.alimentadores) do
		local raio = estado.raioDisco * alim.raioRel
		local ang  = alim.fase + t * alim.vel
		local pos = estado.discoCF * Vector3.new(
			math.cos(ang) * raio,
			math.noise(t * 0.4, alim.fase, 0) * raio * 0.25,
			math.sin(ang) * raio
		)
		-- Attachment olhando para o centro => partículas viajam para dentro.
		alim.att.WorldCFrame = CFrame.lookAt(pos, estado.centro)
	end

	rig.poeira.Rate = 34 * QUALIDADE * estado.intensidade
	rig.attCentro.WorldPosition = estado.centro

	------------------------------------------------------------------ jatos polares
	if rig.jatos then
		local comprimento = estado.raioDisco * 1.9
		for _, jato in ipairs(rig.jatos) do
			jato.att.WorldPosition = estado.discoCF * Vector3.new(
				math.noise(t * 0.7, jato.sinal, 0) * 1.2,
				comprimento * jato.sinal,
				math.noise(0, jato.sinal, t * 0.7) * 1.2
			)
			jato.beam.Enabled = estado.intensidade > 0.15
			jato.beam.Width0 = estado.raioNucleo * 0.85 * (1 + math.sin(t * 8) * 0.08)
			jato.beam.Width1 = estado.raioNucleo * 0.12
		end
	end

	------------------------------------------------------------------------- áudio
	if rig.somLoop then
		rig.somLoop.Volume = 0.75 * estado.intensidade * CONFIG.VOLUME_MASTER
		rig.somLoop.PlaybackSpeed = lerp(0.26, 0.62, estado.progSuave)
	end
end

--==============================================================================
-- 13. CÂMERA — tremor (Perlin), FieldOfView e restauração suave
--==============================================================================

local function atualizarCameraFrame()
	local camera = pegarCamera()
	if not camera then return end

	local dist = (camera.CFrame.Position - estado.centro).Magnitude
	local prox = math.clamp(1 - dist / CONFIG.RAIO_INFLUENCIA, 0, 1)

	-- Amplitude: cresce com a proximidade² e com a intensidade, + impulsos.
	local amp = (prox * prox) * CONFIG.SHAKE_MAX * estado.intensidade + estado.kick

	if amp > 0.0005 then
		local n = os.clock() * CONFIG.SHAKE_FREQ
		local ox = math.noise(n, 0.0, 0.0) * amp
		local oy = math.noise(0.0, n, 0.0) * amp
		local oz = math.noise(0.0, 0.0, n) * amp
		camera.CFrame = camera.CFrame
			* CFrame.new(ox, oy, oz * 0.4)
			* CFrame.Angles(oy * 0.035, ox * 0.035, oz * 0.06)
	end

	camera.FieldOfView = math.clamp(estado.fovBase + estado.fovOffset, 1, 120)
end

local function ligarCamera(ligar)
	if ligar and not estado.cameraLigada then
		-- Prioridade acima da câmera padrão: aplicamos o tremor DEPOIS dela.
		RunService:BindToRenderStep("BuracoNegro_Camera",
			Enum.RenderPriority.Camera.Value + 10, atualizarCameraFrame)
		estado.cameraLigada = true
	elseif not ligar and estado.cameraLigada then
		RunService:UnbindFromRenderStep("BuracoNegro_Camera")
		estado.cameraLigada = false
		local camera = pegarCamera()
		if camera then camera.FieldOfView = estado.fovBase end
	end
end

--==============================================================================
-- 14. CICLO DE VIDA: ativar → atualizar → colapsar → finalizar
--==============================================================================

local finalizar, iniciarColapso

--- Solta um objeto (usado no colapso): pequena explosão e restauração.
local function soltarObjeto(obj)
	if obj.linha then
		obj.linha.objeto = nil
		obj.linha.beam.Enabled = false
		obj.linha.att.Parent = rig.nucleo
		obj.linha = nil
	end
	if obj.clone and obj.clone.Parent then
		rig.attExplosao.WorldPosition = obj.clone.Position
		rig.faiscas:Emit(math.floor(8 * QUALIDADE))
		obj.clone:Destroy()
	end
	restaurarOriginal(obj)
end

--- Clarão + onda final quando o buraco negro implode.
local function flashFinal()
	explodirEm(estado.centro, 2.2)
	dispararOnda()
	estado.flash = 0.85
	estado.kick = 2.2
	estado.fovOffset = estado.fovOffset + 12
	tocar(rig.somColapso, 0.85, 0.35)
end

iniciarColapso = function()
	if estado.fase == "colapso" or estado.fase == "desvanecer" then return end
	estado.fase = "colapso"
	estado.tColapso = 0
	-- Libera todos os objetos restantes de uma vez (com puffs de partículas).
	for i = #estado.objetos, 1, -1 do
		soltarObjeto(estado.objetos[i])
		estado.objetos[i] = nil
	end
	-- Corta a alimentação de partículas: agora o buraco negro só implode.
	for _, alim in ipairs(rig.alimentadores) do
		alim.emissor.Enabled = false
	end
	rig.poeira.Enabled = false
	log("colapso iniciado; consumidos =", estado.consumidos)
end

--- Loop principal: 1 frame = visuais suaves + N passos fixos de simulação.
local function atualizar(dtBruto)
	if not estado.ativo then return end
	local dt = math.min(dtBruto, 1 / 15) -- protege contra picos de lag
	local e = estado
	e.tempo = e.tempo + dt

	------------------------------------------------------------ máquina de estados
	if e.fase == "crescendo" then
		e.progresso = math.clamp(e.tempo / CONFIG.TEMPO_CRESCIMENTO, 0, 1)
		if e.progresso >= 1 then e.fase = "estavel" end
	elseif e.fase == "estavel" then
		e.progresso = 1
		if e.tempo >= CONFIG.TEMPO_VIDA then iniciarColapso() end
	elseif e.fase == "colapso" then
		e.tColapso = e.tColapso + dt
		local k = math.clamp(e.tColapso / CONFIG.TEMPO_COLAPSO, 0, 1)
		e.progresso = 1 - easeIn4(k)
		if k >= 1 then
			-- Clarão + onda final: o rig continua em cena durante o "desvanecer"
			-- para que as partículas e a última onda de choque sejam vistas.
			flashFinal()
			e.fase = "desvanecer"
			e.tSaida = 0
			if rig.somLoop then rig.somLoop:Stop() end
		end
	elseif e.fase == "desvanecer" then
		e.tSaida = e.tSaida + dt
		e.progresso = 0
		if e.tSaida >= CONFIG.TEMPO_SAIDA then
			finalizar()
			return
		end
	end

	-- Suavizações globais (mantêm tudo "manteiga" mesmo com variação de FPS).
	e.progSuave = aproximar(e.progSuave, e.progresso, 6, dt)
	if e.fase == "colapso" or e.fase == "desvanecer" then
		-- Na implosão a escala cai até ~0: o buraco negro "engole a si mesmo".
		e.escala = suavizar(e.progSuave)
	else
		e.escala = CONFIG.ESCALA_INICIAL + (1 - CONFIG.ESCALA_INICIAL) * suavizar(e.progSuave)
	end
	e.intensidade = suavizar(e.progSuave)
	e.kick        = math.max(e.kick - dt * 3.4, 0)
	e.flash       = math.max(e.flash - dt * 2.1, 0)

	------------------------------------------------------------------- FieldOfView
	local camera = pegarCamera()
	local prox = 0
	if camera then
		local dist = (camera.CFrame.Position - e.centro).Magnitude
		prox = math.clamp(1 - dist / CONFIG.RAIO_INFLUENCIA, 0, 1)
	end
	-- Dolly-zoom: FOV sobe conforme a intensidade e a proximidade.
	local alvoFov = CONFIG.FOV_EXTRA * e.intensidade * (0.35 + 0.65 * prox) + e.flash * 10
	e.fovOffset = aproximar(e.fovOffset, alvoFov, 4.5, dt)

	--------------------------------------------------------------- pós-processamento
	atualizarPosProcessamento(prox, dt)

	--------------------------------------------------------------------- visuais
	atualizarVisual(dt)
	atualizarOndas(dt)   -- segue rodando no "desvanecer": a onda final completa
	atualizarLinhas()

	if e.fase == "desvanecer" then
		-- Rescaldo: nada mais a simular, só o clarão/ondas terminando de tocar.
		return
	end

	----------------------------------------------------- varredura de novos objetos
	e.acumScan = e.acumScan + dt
	if e.acumScan >= CONFIG.INTERVALO_SCAN then
		e.acumScan = 0
		if e.fase ~= "colapso" then
			varrer()
			atualizarAtribuicaoLinhas()
			-- Ajusta velocidade das partículas sugadas ao tamanho atual.
			local vel = math.max(estado.raioDisco * 2.2, 6)
			for _, alim in ipairs(rig.alimentadores) do
				alim.emissor.Speed = NumberRange.new(vel * 0.8, vel * 1.25)
				alim.emissor.Enabled = true
			end
			rig.poeira.Enabled = true
		end
	end

	-------------------------------------------------------- ondas de choque periódicas
	e.acumOnda = e.acumOnda + dt
	if e.acumOnda >= CONFIG.INTERVALO_ONDA and e.fase ~= "colapso" then
		e.acumOnda = 0
		dispararOnda()
	end

	-------------------------------------------- simulação com passo fixo (60 Hz)
	e.acumFisica = e.acumFisica + dt
	local passos = 0
	while e.acumFisica >= PASSO_FIXO and passos < 4 do
		passoFisica(PASSO_FIXO)
		e.acumFisica = e.acumFisica - PASSO_FIXO
		passos = passos + 1
	end
	if passos >= 4 then e.acumFisica = 0 end -- descarta atraso acumulado
end

--- Encerra tudo e devolve o mundo ao normal.
finalizar = function()
	if not estado.ativo then return end
	estado.ativo = false
	estado.fase = "inativo"

	-- Loop e câmera
	if estado.conexaoLoop then
		estado.conexaoLoop:Disconnect()
		estado.conexaoLoop = nil
	end
	ligarCamera(false)

	-- IMPORTANTE: soltar os beams ANTES de destruir os clones, senão os
	-- Attachments (que ficam dentro dos clones) seriam destruídos junto.
	if rig then
		for _, linha in ipairs(rig.linhas) do
			if linha.objeto then linha.objeto.linha = nil end
			linha.objeto = nil
			linha.beam.Enabled = false
			pcall(function()
				if linha.att.Parent ~= rig.nucleo then linha.att.Parent = rig.nucleo end
			end)
		end
	end

	-- Objetos
	for i = #estado.objetos, 1, -1 do
		local obj = estado.objetos[i]
		if obj.clone and obj.clone.Parent then obj.clone:Destroy() end
		restaurarOriginal(obj)
		estado.objetos[i] = nil
	end
	-- Garante que NENHUMA Part fique invisível por engano.
	for parte in pairs(estado.capturados) do
		if parte and parte.Parent then
			pcall(function() parte.LocalTransparencyModifier = 0 end)
		end
	end
	estado.capturados = {}

	-- Rig
	if rig then
		if rig.jatos then
			for _, jato in ipairs(rig.jatos) do jato.beam.Enabled = false end
		end
		for _, onda in ipairs(rig.ondas) do
			onda.ativa = false
			onda.modelo.Parent = nil
		end
		for _, alim in ipairs(rig.alimentadores) do alim.emissor.Enabled = false end
		rig.poeira.Enabled = false
		if rig.somLoop then rig.somLoop:Stop() end
		rig.raiz.Parent = nil
	end

	resetarPosProcessamento()
	estado.fovOffset = 0
	estado.kick = 0
	estado.flash = 0
	estado.cooldownAte = os.clock() + CONFIG.COOLDOWN
	atualizarGui()
	task.delay(CONFIG.COOLDOWN, atualizarGui)
	log("finalizado")
end

--- Ativa o buraco negro à frente do personagem.
local function ativar()
	local personagem = jogador.Character
	local raizPersonagem = personagem and personagem:FindFirstChild("HumanoidRootPart")
	if not raizPersonagem then return end

	construirRig()
	criarPosProcessamento()

	-- Posição: ~10 studs à frente + altura configurada.
	local cfPersonagem = raizPersonagem.CFrame
	local centro = cfPersonagem.Position
		+ cfPersonagem.LookVector * CONFIG.DISTANCIA_SPAWN
		+ Vector3.new(0, CONFIG.ALTURA_SPAWN, 0)

	-- Reinicia o estado.
	estado.ativo = true
	estado.fase = "crescendo"
	estado.tempo = 0
	estado.tColapso = 0
	estado.tSaida = 0
	estado.progresso = 0
	estado.progSuave = 0
	estado.escala = CONFIG.ESCALA_INICIAL
	estado.intensidade = 0
	estado.centro = centro
	estado.discoCF = CFrame.new(centro)
		* CFrame.Angles(math.rad(CONFIG.INCLINACAO_X), rnd:NextNumber(0, 6.28), math.rad(CONFIG.INCLINACAO_Z))
	estado.objetos = {}
	estado.capturados = {}
	estado.acumFisica = 0
	estado.acumScan = CONFIG.INTERVALO_SCAN -- varre já no primeiro frame
	estado.acumOnda = CONFIG.INTERVALO_ONDA * 0.45
	estado.consumidos = 0
	estado.kick = 0.55
	estado.flash = 0.35
	estado.fovOffset = 0
	memoHumanoide = {}

	local camera = pegarCamera()
	estado.fovBase = camera and camera.FieldOfView or 70

	-- Coloca o rig em cena.
	rig.raiz.Parent = workspace
	ligarPosProcessamento(true)
	rig.attCentro.WorldPosition = centro
	if rig.somLoop then
		rig.somLoop.Volume = 0
		rig.somLoop:Play()
	end
	tocar(rig.somSurgimento, 0.6, 0.55)

	ligarCamera(true)
	estado.conexaoLoop = RunService.RenderStepped:Connect(atualizar)
	atualizarGui()
	log("ativado em", centro)
end

--- Alterna: se estiver ativo, antecipa o colapso; senão, ativa (respeita cooldown).
acionar = function()
	if estado.ativo then
		if estado.fase == "crescendo" or estado.fase == "estavel" then
			iniciarColapso()
		end
		return
	end
	if os.clock() < estado.cooldownAte then return end
	ativar()
end

--==============================================================================
-- 15. ENTRADAS (teclado, gamepad, toque) E SEGURANÇA
--==============================================================================

UserInputService.InputBegan:Connect(function(input, processadoPelaGui)
	if processadoPelaGui then return end -- não rouba o foco de caixas de texto
	if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == CONFIG.TECLA then
		acionar()
	elseif input.UserInputType == Enum.UserInputType.Gamepad1 and input.KeyCode == CONFIG.TECLA_GAMEPAD then
		acionar()
	end
end)

-- Se o personagem morrer/resetar, encerramos com segurança (sem deixar Parts
-- invisíveis nem efeitos presos na tela).
jogador.CharacterRemoving:Connect(function()
	if estado.ativo then finalizar() end
end)

jogador.CharacterAdded:Connect(function(personagem)
	local humanoide = personagem:WaitForChild("Humanoid", 5)
	if humanoide then
		humanoide.Died:Connect(function()
			if estado.ativo then finalizar() end
		end)
	end
end)

-- Limpeza total caso o script seja removido (ex.: troca de mapa).
script.Destroying:Connect(function()
	if estado.ativo then finalizar() end
	if fx then
		for _, efeito in pairs(fx) do
			pcall(function() efeito:Destroy() end)
		end
		fx = nil
	end
	if rig and rig.raiz then
		pcall(function() rig.raiz:Destroy() end)
	end
	if gui and gui.tela then
		pcall(function() gui.tela:Destroy() end)
	end
end)

--==============================================================================
-- 16. INICIALIZAÇÃO
--==============================================================================

construirGui()                -- botão para mobile (ou sempre, via CONFIG)
criarPosProcessamento()       -- efeitos de tela prontos e desligados
task.defer(construirRig)      -- pré-constrói o rig fora do frame crítico
atualizarGui()

print("[BuracoNegro] Pronto! Pressione " .. CONFIG.TECLA.Name ..
	(EH_TOUCH and " ou use o botão na tela." or "."))
