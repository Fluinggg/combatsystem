local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AnimationModule = require(ReplicatedStorage.Modules.AnimationModule)

local DashClient = {}

local player = Players.LocalPlayer


local DashData = require(ReplicatedStorage.GameData.DashData)


local DashAnimations = {
	Left = "SideDashLeft",
	Right = "SideDashRight",
	Back = "BackDash",
}


local EvasiveColor1 = Color3.fromRGB(150, 150, 150)
local EvasiveColor2 = Color3.fromRGB(80, 160, 255)
local EvasiveColor3 = Color3.fromRGB(80, 220, 120)
local EvasiveColor4 = Color3.fromRGB(255, 150, 50)
local EvasiveColor5 = Color3.fromRGB(255, 210, 60)

local CurrentDash = nil
local CurrentDashAttachment = nil
local CurrentDashTrack = nil

-- checks which direction the player is dashing in the world
local function WorldDashDirection(direction)

	local cameraRight = Workspace.CurrentCamera.CFrame.RightVector
	if direction == "Right" then
		return cameraRight
	elseif direction == "Left" then
		return -cameraRight
	end
	return Vector3.new(-cameraRight.Z, 0, cameraRight.X)
end

-- direction the character faces
local function FacingDirection(root)
	local x, y, z = root.CFrame:ToOrientation()
	return CFrame.Angles(0, y, 0).LookVector
end

--main dashing function sidedash and front dash depending what the player pressed
function DashClient:StartDash(direction)
	local character = player.Character
	if not character then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	-- cancels the previous dash 
	DashClient:Stop()


	local state = nil
	local animation = nil
	local speed = nil
	local endSpeed = nil
	local dashseconds = nil
	local slowdownStart = nil
	local priority = nil



	if direction == "Front" then
		state = "Dashing"
		animation = "FrontDash"
		speed = DashData.FrontSpeed
		endSpeed = DashData.FrontEndSpeed
		dashseconds = DashData.FrontSeconds
		slowdownStart = DashData.FrontSlowdownStart
		priority = Enum.AnimationPriority.Action
	else
		state = "SideDashing"
		animation = DashAnimations[direction]
		speed = DashData.SideSpeed
		endSpeed = DashData.SideEndSpeed
		dashseconds = DashData.SideSeconds
		slowdownStart = DashData.SideSlowdownStart
		priority = Enum.AnimationPriority.Action2
	end


	--applies speed to the player making him dash
	local attachment = Instance.new("Attachment")
	local v = Instance.new("LinearVelocity")
	v.Attachment0 = attachment
	--forcelimits disabled so the dash is not affected by anything
	v.ForceLimitsEnabled = false
	v.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	v.PrimaryTangentAxis = Vector3.xAxis
	v.SecondaryTangentAxis = Vector3.zAxis
	v.Parent = attachment
	attachment.Parent = root
	
	-- playing the animation using animationmodule
	local dashTrack = AnimationModule.Play(character, animation, {
		Looped = false,
		Speed = DashData.AnimationSpeed,
		Fade = 0.05,
		Priority = priority,
	})

	CurrentDash = state
	CurrentDashAttachment = attachment
	CurrentDashTrack = dashTrack

	--when the dash started
	local dashStartTime = os.clock()

	--dash loop
	task.spawn(function()
		--is stopped by Stop function so when the attachment is changed
		while CurrentDashAttachment == attachment do
			--percentage of the dash being done so 0 is started 1 is finished
			-- how many seconds ago the dash started divided by how long the dash lasts
			local dashProgress = (os.clock() - dashStartTime) / dashseconds
			if dashProgress >= 1 then
				--if the dash finished normally and didnt hit anything player is slowly recovering from it
				--used for normal front dash
				if state == "Dashing" then
					DashClient:Stop(DashData.FrontMissReturnSeconds)
				else
					--side dash stop
					DashClient:Stop()
				end
				return
			end
			--determines the spped of dash if the progress reached the slowdown start the speed start to slow down
			local dashSpeed = speed
			if dashProgress > slowdownStart then
				--how long the slowdown is 0.4 is the last 40% of the dash
				local slowdownLength = 1 - slowdownStart
				--progress of the slowdown 0 is start of slowdown and 1 is the end of dash
				--how much of the dash was completed minus the start of slowdown divided by the remaining time of the dash
				local slowdownProgress = (dashProgress - slowdownStart) / slowdownLength
				--
				dashSpeed = speed + (endSpeed - speed) * slowdownProgress
			end
			--updating the direction of the dash depending on where the player is looking so when he
			-- rotates his camera the dash turns with it
			local worldDirection = nil
			if direction == "Front" then
				worldDirection = FacingDirection(root)
			else
				worldDirection = WorldDashDirection(direction)
			end
			local worldVelocity = worldDirection * dashSpeed
			--sets the dash speed, plane only takes x and z so the player can still fall
			v.PlaneVelocity = Vector2.new(worldVelocity.X, worldVelocity.Z)
			--freezes the animation in the dash pose until the dash ends
			if dashTrack and dashTrack.TimePosition >= DashData.AnimationPoseTime then
				dashTrack:AdjustSpeed(0)
			end
			
			task.wait()
		end
	end)
end

--gets the side dash direction from where the player walks
function DashClient:getSideDashDirection()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.MoveDirection.Magnitude < 0.01 then
		return nil
	end
	local moveDirection = humanoid.MoveDirection.Unit
	--checks if the player walks right left or back from the camera so the side dash goes that way
	--dot 1 means walking that way
	--dot 0 means walking sideways to it
	--dot -1 means walking the opposite way
	--above 0.5 is close enough
	if moveDirection:Dot(WorldDashDirection("Right")) > 0.5 then
		return "Right"
	elseif moveDirection:Dot(WorldDashDirection("Left")) > 0.5 then
		return "Left"
	elseif moveDirection:Dot(WorldDashDirection("Back")) > 0.5 then
		return "Back"
	end
	--none of them matched so the player walks forward and does a front dash
	return nil
end

-- returns whether a dash is running right now
function DashClient:IsDashing()
	return CurrentDash ~= nil
end

-- state name of the running dash, or nil
function DashClient:getCurrentDash()
	return CurrentDash
end

--ends the dash loop deleting the linearvelocity and stopping the animation
function DashClient:Stop(returnSeconds)
	CurrentDash = nil
	if CurrentDashAttachment then
		--destroyes the attachment and the linearvelocity so the player stops dashing
		CurrentDashAttachment:Destroy()
		CurrentDashAttachment = nil
	end
	--stops the animation
	if CurrentDashTrack then
		local fadeSeconds = returnSeconds
		if not fadeSeconds then
			fadeSeconds = DashData.AnimationReturnSeconds
		end
		CurrentDashTrack:Stop(fadeSeconds)
		CurrentDashTrack = nil
	end
end

--ends the dash and stops the character when front dash hit someonbe
function DashClient:Brake()
	DashClient:Stop()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		--stops the player when he hit someone but he can still fall down
		root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
	end
end

--updating the evasive bar gui
function DashClient:UpdateEvasiveBar(evasiveCharge)
	local evasiveGui = player.PlayerGui:FindFirstChild("EvasiveGui")
	local evasiveFill = evasiveGui and evasiveGui:FindFirstChild("Fill", true)
	local evasiveFillImage = evasiveFill and evasiveFill:FindFirstChild("FillImage")
	if not evasiveFillImage then
		return
	end
	--keeps the bar between 0 and 1 so it doesnt go over the bar
	local evasiveProgress = math.clamp(evasiveCharge / DashData.EvasiveDamageToFill, 0, 1)
	--sets the size of the bar depending on how much evasive charge the player has
	evasiveFill.Size = UDim2.fromScale(evasiveProgress, 1)
	-- the color changes at 25%, 50%, 75% and 100%
	if evasiveProgress >= 1 then
		evasiveFillImage.ImageColor3 = EvasiveColor5
	elseif evasiveProgress >= 0.75 then
		evasiveFillImage.ImageColor3 = EvasiveColor4
	elseif evasiveProgress >= 0.5 then
		evasiveFillImage.ImageColor3 = EvasiveColor3
	elseif evasiveProgress >= 0.25 then
		evasiveFillImage.ImageColor3 = EvasiveColor2
	else
		evasiveFillImage.ImageColor3 = EvasiveColor1
	end
end

return DashClient
