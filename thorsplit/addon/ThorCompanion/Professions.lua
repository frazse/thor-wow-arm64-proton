-- Professions on the second screen: your professions with their skill, an
-- Open button for each (casts the profession, as its spellbook entry
-- does), the open profession's recipes by category with how many you can
-- make now, and the selected recipe's reagents, requirements and cooldown
-- with Create 1 / Create 5 / Create all, Stop and Track. A short log says
-- what was just made.
-- The native crafting session stays open while the companion shows its recipes.
local _,C=...
local function txt(v,f) return C.text(v,f) end
local function num(v) return C.number(v) end
local function call(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b,c,d,e,f,g,h,i=pcall(fn,...)
    if ok then return a,b,c,d,e,f,g,h,i end
end
local T=C_TradeSkillUI
local function combat() return InCombatLockdown and InCombatLockdown() end
local function count(item)
    return num((C_Item and C_Item.GetItemCount and call(C_Item.GetItemCount,item)) or (GetItemCount and call(GetItemCount,item))) or 0
end
local function itemName(id) return txt((C_Item and C_Item.GetItemNameByID and call(C_Item.GetItemNameByID,id)) or (GetItemInfo and (call(GetItemInfo,id))),"item "..tostring(id)) end
-- skill-up chance by the game's difficulty: optimal, medium, easy, trivial
local DIFF={[0]={1,.5,.25},{1,1,0},{.25,.75,.25},{.5,.5,.5}}
local DIFFNAME={orange=0,optimal=0,yellow=1,medium=1,green=2,easy=2,gray=3,grey=3,trivial=3}

-- your professions: { name, icon, skill, max, spell }
local function professions()
    local out={}
    if GetProfessions then
        local slots={call(GetProfessions)}
        for slot=1,6 do
            local i=slots[slot]
            if i then
                local name,icon,skill,max,_,_,line=call(GetProfessionInfo,i)
                if name then out[#out+1]={name=txt(name),icon=icon,skill=num(skill),max=num(max),line=num(line)} end
            end
        end
    end
    if #out==0 and GetNumSkillLines then
        -- (the older skill list: its "Professions" and "Secondary Skills" headers)
        local inProf=false
        for i=1,(num(call(GetNumSkillLines)) or 0) do
            local name,header,_,rank,_,_,max=call(GetSkillLineInfo,i)
            name=txt(name)
            if header then inProf=(name==TRADE_SKILLS or name=="Professions" or name==SECONDARY_SKILLS or name=="Secondary Skills")
            elseif inProf and name~="" then out[#out+1]={name=name,skill=num(rank),max=num(max)} end
        end
    end
    if T and T.GetAllProfessionTradeSkillLines then
        local seen={}
        local byName={}
        local allowNew=#out==0
        for _,p in ipairs(out) do byName[p.name]=p end
        for _,line in ipairs(call(T.GetAllProfessionTradeSkillLines) or {}) do
            local info=call(T.GetProfessionInfoBySkillLineID,line)
            local skill=type(info)=="table" and num(info.skillLevel)
            local name=type(info)=="table" and txt(info.parentProfessionName or info.professionName) or ""
            if name~="" and byName[name] then
                byName[name].line=byName[name].line or line
                byName[name].icon=byName[name].icon or call(T.GetTradeSkillTexture,line)
            elseif allowNew and skill and skill>0 and name~="" and not seen[name] then
                seen[name]=true
                out[#out+1]={name=name,icon=call(T.GetTradeSkillTexture,line),skill=skill,max=num(info.maxSkillLevel),line=line}
            end
        end
    end
    -- (the spell that opens each one, and its icon)
    for _,p in ipairs(out) do
        local info=C_Spell and C_Spell.GetSpellInfo and call(C_Spell.GetSpellInfo,p.name)
        if type(info)=="table" then p.spell=info.name; p.icon=p.icon or info.iconID end
        if not p.spell and GetSpellInfo then local n,_,ic=call(GetSpellInfo,p.name); p.spell=n; p.icon=p.icon or ic end
    end
    return out
end
function C.professionSkill(name)
    for _,profession in ipairs(professions()) do
        if profession.name==name then return profession.skill,true end
    end
end
local GATHER={Herbalism=true,Mining=true,Skinning=true,Fishing=true}

-- the open profession, read from the game: { name, skill, max, recipes = {...} }
local function cacheDb()
    C.db.professions=C.db.professions or {}
    return C.db.professions
end
local function craftingWindow()
    local frame=_G.ProfessionsFrame or _G.TradeSkillFrame
    local page=frame and frame.CraftingPage
    return frame and frame:IsShown() and (not page or page:IsShown()) and frame or nil
end
local function skillThresholds(recipe)
    local thresholds=recipe.thresholds
    if type(thresholds)~="table" then thresholds=recipe.difficulty end
    if type(thresholds)=="table" then
        local yellow=num(thresholds.yellow or thresholds[2])
        local grey=num(thresholds.grey or thresholds[4])
        if yellow and grey and grey>=yellow then return yellow,grey end
    end
    local low,high=num(recipe.trivialLow),num(recipe.trivialHigh)
    if low and high and high>=low then return low,high end
end

local function readRecipe(id,cats)
    local r=call(T.GetRecipeInfo,id)
    if type(r)~="table" or r.learned~=true then return end
    local cat=r.categoryID and cats[r.categoryID]
    if r.categoryID and cat==nil then
        local ci=call(T.GetCategoryInfo,r.categoryID)
        cat=type(ci)=="table" and txt(ci.name) or "Other"
        cats[r.categoryID]=cat
    end
    local reag={}
    local sch=call(T.GetRecipeSchematic,id,false)
    local basic=Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic or 1
    if type(sch)=="table" and type(sch.reagentSlotSchematics)=="table" then
        for _,slot in ipairs(sch.reagentSlotSchematics) do
            local first=type(slot.reagents)=="table" and slot.reagents[1]
            -- (required reagents only: reagentType 1 where it's given)
            if first and first.itemID and slot.required~=false and (slot.reagentType==nil or slot.reagentType==basic) then
                reag[#reag+1]={item=first.itemID,need=num(slot.quantityRequired) or 1}
            end
        end
    end
    local diff=num(r.relativeDifficulty)
    local difficulty=Enum and Enum.TradeskillRelativeDifficulty
    if difficulty then
        diff=diff==difficulty.Optimal and 0 or diff==difficulty.Medium and 1 or diff==difficulty.Easy and 2 or 3
    elseif not diff and type(r.difficulty)=="string" then diff=DIFFNAME[r.difficulty:lower()] end
    local special=type(sch)=="table" and sch.recipeType
    local types=Enum and Enum.TradeskillRecipeType
    local needsTarget=types and special~=nil and (special==types.Enchant or special==types.Salvage) or false
    local yellow,grey=skillThresholds(r)
    return {id=id,yellow=yellow,grey=grey,name=txt(r.name),icon=r.icon,cat=cat or "Other",diff=r.canSkillUp==false and 3 or diff or 3,
        avail=num(call(T.GetCraftableCount,id)) or num(r.numAvailable),reagents=reag,needsTarget=needsTarget,
        out=type(sch)=="table" and sch.outputItemID or nil}
end

local function sortRecipes(list)
    table.sort(list,function(a,b) if a.cat~=b.cat then return a.cat<b.cat end return a.name<b.name end)
end

local function readOpen()
    local ids=T and (T.GetAllRecipeIDs or T.GetFilteredRecipeIDs)
    if not ids then return nil end
    if call(T.IsDataSourceChanging) then return nil end
    if not craftingWindow() and T.IsTradeSkillReady and not call(T.IsTradeSkillReady) then return nil end
    if call(T.IsTradeSkillLinked) or call(T.IsTradeSkillGuild) then return nil end
    local base=call(T.GetBaseProfessionInfo)
    local child=call(T.GetChildProfessionInfo)
    local pname=type(child)=="table" and txt(child.parentProfessionName or child.professionName) or nil
    if not pname or pname=="" then
        pname=type(base)=="table" and txt(base.parentProfessionName or base.professionName) or nil
    end
    if not pname or pname=="" then
        local info=T.GetTradeSkillLine and {call(T.GetTradeSkillLine)}
        pname=info and txt(info[2]) or nil
    end
    if not pname or pname=="" then return nil end
    local cats={}
    local list={}
    local recipeIDs=call(ids)
    if type(recipeIDs)~="table" then return nil end
    for _,id in ipairs(recipeIDs) do
        local recipe=readRecipe(id,cats)
        if recipe then list[#list+1]=recipe end
    end
    sortRecipes(list)
    local info=type(child)=="table" and (num(child.maxSkillLevel) or 0)>0 and child or base
    local out={name=pname,skill=type(info)=="table" and num(info.skillLevel) or nil,
        max=type(info)=="table" and num(info.maxSkillLevel) or nil,recipes=list,live=true}
    -- (kept, without the live counts, for when it's closed)
    local keep={}
    for i,r in ipairs(list) do keep[i]={id=r.id,name=r.name,icon=r.icon,cat=r.cat,diff=r.diff,reagents=r.reagents,out=r.out,needsTarget=r.needsTarget,
        yellow=r.yellow,grey=r.grey} end
    cacheDb()[pname]={recipes=keep,skill=out.skill,max=out.max,at=time()}
    return out
end
-- Learned recipes can arrive while the trainer owns the screen and the
-- profession window is closed. Update the cache from confirmed game data.
local function cacheLearnedRecipe(id)
    if not (T and id and C.db) then return end
    local recipe=readRecipe(id,{})
    if not recipe then return end
    local line,_,parent=call(T.GetTradeSkillLineForRecipe,id)
    local info=call(T.GetProfessionInfoBySkillLineID,parent or line)
    local name=type(info)=="table" and txt(info.parentProfessionName or info.professionName)
    for _,p in ipairs(professions()) do
        if p.name==name or (p.line and (p.line==parent or p.line==line)) then
            local db=cacheDb()
            local cache=db[p.name] or {recipes={}}
            db[p.name]=cache
            recipe.avail=nil
            for i,old in ipairs(cache.recipes) do
                if old.id==id then table.remove(cache.recipes,i); break end
            end
            cache.recipes[#cache.recipes+1]=recipe
            sortRecipes(cache.recipes)
            return true
        end
    end
end
-- how many you can make from your bags
local function makeable(r)
    if r.avail then return r.avail end
    if not r.reagents or #r.reagents==0 then return nil end
    local n
    for _,g in ipairs(r.reagents) do
        local can=math.floor(count(g.item)/(g.need or 1))
        n=n and math.min(n,can) or can
    end
    return n
end

-- Rank thresholds and secondary-profession unlocks in WoW Forever.
-- https://raiddex.com/en/wow-forever/guides/expert-artisan-trainers
local EXPERT_BOOK={Cooking="Expert Cookbook",["First Aid"]="Expert First Aid - Under Wraps",Fishing="Expert Fishing - The Bass and You"}
local ARTISAN_QUEST={Cooking="Clamlette Surprise",["First Aid"]="Triage",Fishing="Nat Pagle, Angler Extreme"}
local EXPERT={
    Alchemy={"Ainethil in Darnassus","Herbert Halsey in Undercity"},
    Blacksmithing={"Bengus Deepforge in Ironforge","Saru Steelfury in Orgrimmar"},
    Enchanting={"Kitta Firewind in Elwynn Forest","Hgarth in Stonetalon Mountains"},
    Engineering={"Springspindle Fizzlegear in Ironforge","Roxxik in Orgrimmar"},
    Leatherworking={"Telonis in Darnassus","Una in Thunder Bluff"},
    Tailoring={"Georgio Bolero in Stormwind","Josef Gregorian in Undercity"},
}
local ARTISAN={
    Alchemy={"Kylanna Windwhisper in Feralas","Rogvar in Swamp of Sorrows"},
    Blacksmithing={"Brikk Keencraft in Booty Bay"},
    Enchanting={"Annora in Uldaman"},
    Engineering={"Buzzek Bracketswing in Gadgetzan"},
    Leatherworking={"Drakk Stonehand in the Hinterlands","Hahrana Ironhide in Feralas"},
    Tailoring={"Timothy Worthington in Theramore","Daryl Stack in Tarren Mill"},
}
local function trainerFor(list,name)
    local trainers=list[name]
    if not trainers then return "a profession trainer" end
    return (call(UnitFactionGroup,"player")=="Horde" and trainers[2]) or trainers[1]
end
local function rankHint(data)
    local skill,cap=data.skill,data.max
    if not (skill and cap and cap>0) then return "" end
    if skill>=cap and cap>=300 then return "Maximum skill reached." end
    if cap==150 and EXPERT_BOOK[data.name] then return "At 125: read "..EXPERT_BOOK[data.name].."." end
    if cap==225 and ARTISAN_QUEST[data.name] then return "At 225 and level 35: complete "..ARTISAN_QUEST[data.name].."." end
    if cap==75 then return "Journeyman: visit a trainer from skill 50." end
    if cap==150 then return "Expert at 125: "..trainerFor(EXPERT,data.name).."." end
    if cap==225 then return "Artisan at 200: "..trainerFor(ARTISAN,data.name).."." end
    return ""
end
local function rankRecipes(recipes)
    local ranked={}
    for _,recipe in ipairs(recipes) do
        if recipe.diff<3 then
            local missing=0
            for _,r in ipairs(recipe.reagents or {}) do missing=missing+math.max(0,r.need-count(r.item)) end
            ranked[#ranked+1]={recipe=recipe,can=makeable(recipe) or 0,missing=missing}
        end
    end
    table.sort(ranked,function(a,b)
        if (a.can>0)~=(b.can>0) then return a.can>0 end
        if a.recipe.diff~=b.recipe.diff then return a.recipe.diff<b.recipe.diff end
        if a.missing~=b.missing then return a.missing<b.missing end
        if a.recipe.name~=b.recipe.name then return a.recipe.name<b.recipe.name end
        return a.recipe.id<b.recipe.id
    end)
    local list={}
    for i,entry in ipairs(ranked) do list[i]=entry.recipe end
    return list
end
-- Published craft estimates, which include failed skill-ups on yellow/green recipes.
-- https://www.wowhead.com/forever/profession-leveling-guides/tailoring?guide=6
-- https://www.icy-veins.com/wow-forever/cooking-leveling-guide
local LEVELING_ROUTES={
    Tailoring={
        {1,43,"Bolt of Linen Cloth",54,2963}, {43,45,"Brown Linen Vest",2,2385},
        {45,70,"Linen Belt",33,8776}, {70,75,"Reinforced Linen Cape",7,2397},
        {75,81,"Bolt of Woolen Cloth",12,2964}, {81,100,"Woolen Cape",27,2402},
        {100,110,"Bolt of Silk Cloth",10,3839}, {110,125,"Double-stitched Woolen Shoulders",19,3848},
        {125,132,"Azure Silk Hood",7,8760}, {132,139,"Lesser Wizard's Robe",8,6690},
        {139,140,"Formal White Shirt",1,3871}, {140,149,"Bolt of Mageweave",11,3865},
        {149,160,"Earthen Vest",11,8764}, {160,170,"Robe of Power",10,8770},
        {170,180,"Black Mageweave Vest",10,12048}, {180,190,"Orange Mageweave Shirt",11,12061},
        {190,205,"Black Mageweave Gloves",17,12053}, {205,214,"Bolt of Runecloth",11,18401},
        {214,234,"Runecloth Belt",21,18402}, {234,250,"Runecloth Cloak",18,18409},
        {250,260,"Runecloth Boots",12,18423}, {260,280,"Runecloth Cuffs",25,1257487},
        {280,285,"Wisdom of the Timbermaw",8,23662}, {285,292,"Venomspew Gloves",7,1297120},
        {292,299,"Venomspew Cord",9,1297121}, {299,300,"Venomspew Footpads",4,1297122},
    },
    Cooking={
        {1,50,"Roasted Boar Meat",52,2681,"Charred Wolf Meat",2679},
        {50,90,"Coyote Steak",40,2684,"Boiled Clams",5525},
        {90,130,"Dry Pork Ribs",42,2687}, {130,175,"Curiously Tasty Omelet",46,3665},
        {175,225,"Roast Raptor",52,12210},
        {225,285,"Tender Wolf Steak",68,18045,"Monster Omelet",12218},
        {285,300,"Tender Wolf Steak",52,18045,"Monster Omelet",12218},
    },
}
local function remainingCrafts(first,last,planned,skill,recipe)
    local start=math.max(first,skill or first)
    if start>=last then return 0 end
    local yellow,grey=recipe and recipe.yellow,recipe and recipe.grey
    if yellow and grey then
        if last>grey then return nil end
        local expected=0
        for rank=start,last-1 do
            expected=expected+(rank<yellow and 1 or (grey-yellow)/(grey-rank))
        end
        return math.ceil(expected)
    end
    local points=last-start
    return math.max(points,math.ceil(planned*points/(last-first)))
end

-- Prefer the local guide-only import, then the full XE Economy addon.
local function xeSteps(data)
    local xe=_G.XEQoL
    local guides=_G.ThorCompanionXEProfessionData or (xe and xe.ProfData)
    local routes=guides and guides.routes
    if not routes then return end
    local route=routes[data.line]
    if not route then
        for _,entry in pairs(routes) do
            if entry.name==data.name then route=entry; break end
        end
    end
    return route and route.steps
end

local function routeRecipes(data)
    if not data then return end
    local xe=xeSteps(data)
    local route=xe or LEVELING_ROUTES[data.name]
    if not route or #route==0 then return end
    local byName,byID,byOutput,list={},{},{},{}
    for _,r in ipairs(data.recipes) do
        byName[r.name],byID[r.id]=r,r
        if r.out then byOutput[r.out]=r end
    end
    local current
    for i,step in ipairs(route) do
        local first,last,name,crafts,spell,output,alt
        if xe then
            first,last,name,crafts=step.from,step.to,step.n,step.crafts
            spell,output=step.spell,step.item
        else
            local reference,alternate,alternateOutput
            first,last,name,crafts,reference,alternate,alternateOutput=unpack(step)
            if data.name=="Cooking" then output=reference else spell=reference end
            alt=alternate and (byOutput[alternateOutput] or byName[alternate])
        end
        local recipe=byID[spell] or byOutput[output] or byName[name]
        if alt and (not recipe or (makeable(alt) or 0)>(makeable(recipe) or 0)) then recipe=alt end
        local row={}
        if recipe then for k,v in pairs(recipe) do row[k]=v end end
        row.id=(xe and "xe:" or "leveling:")..i
        row.recipe=recipe
        row.out,row.previewSpell=row.out or output,spell
        row.name=recipe and recipe.name or name
        row.cat=recipe and recipe.cat or "Unlearned"
        row.diff=recipe and recipe.diff or 3
        row.first,row.last=first,last
        if xe then
            local colors=step.c
            if not row.yellow and colors and colors[2] and colors[4] and colors[4]>=colors[2] then
                row.yellow,row.grey=colors[2],colors[4]
            end
            if not row.reagents and step.r then
                row.reagents={}
                for j,g in ipairs(step.r) do row.reagents[j]={item=g[1],need=g[2]} end
            end
            local faction=UnitFactionGroup and UnitFactionGroup("player")
            row.where=step.where or (faction=="Horde" and step.whereH or step.whereA)
            row.note=step.note
            row.trainerSkill=step.src=="trainer" and step.srcSkill or nil
        end
        row.crafts=remainingCrafts(first,last,crafts or last-first,data.skill,row)
        row.done=data.skill and data.skill>=last or false
        if not current and not row.done then current=i end
        list[i]=row
    end
    return list,current or #list,xe and true or false
end
-- The trainer uses the same route precedence as the Professions panel.
function C.professionGuideRecipes()
    local byName={}
    for _,profession in ipairs(professions()) do
        profession.recipes={}
        local rows=routeRecipes(profession)
        for _,row in ipairs(rows or {}) do
            local key=row.name:lower()
            local brackets=byName[key] or {}
            brackets[#brackets+1]=("%s %d–%d"):format(profession.name,row.first,row.last)
            byName[key]=brackets
        end
    end
    return byName
end

local function resultText(recipe)
    local id=num(recipe.id) or recipe.previewSpell
    local tooltip=C_TooltipInfo
    local output=recipe.out
    if not output and id then
        local schematic=call(T and T.GetRecipeSchematic,id,false)
        if type(schematic)=="table" then output=num(schematic.outputItemID) end
    end
    local link=id and call(T and T.GetRecipeItemLink,id)
    local result=id and call(tooltip and tooltip.GetRecipeResultItem,id)
    if not (C.readable(result) and type(result)=="table") then result=nil end
    if result then
        local resultLink=txt(result.hyperlink)
        if resultLink~="" then link=resultLink end
    end
    link=txt(link)
    if not output then output=tonumber(link:match("item:(%d+)")) end
    local item=link~="" and link or output
    local description,compare="",""
    if item then
        if link=="" and output then
            local _,itemLink=call((C_Item and C_Item.GetItemInfo) or GetItemInfo,output)
            link=txt(itemLink)
        end
        if not result or not result.lines or #result.lines<2 then
            result=call(tooltip and tooltip.GetHyperlink,link~="" and link or ("item:"..output))
            if not result and output then result=call(tooltip and tooltip.GetItemByID,output) end
        end
        if C.readable(result) and type(result)=="table" and C.readable(result.lines) and type(result.lines)=="table" then
            description=C.itemTooltipText(result.lines)
        end
        local _,_,_,equip=call((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant,item)
        local slot=txt(equip)
        if slot~="" and slot~="INVTYPE_NON_EQUIP" and C.equippedFor and C.compareLines then
            local equipped=C.equippedFor(slot)
            if equipped then compare=C.compareLines(link~="" and link or ("item:"..output),equipped,5)
            else compare="Nothing equipped in this slot." end
        end
        if description=="" and output and C_Item then call(C_Item.RequestLoadItemDataByID,output) end
    end
    if description=="" and id then
        description=txt(call(T and T.GetRecipeDescription,id,{}))
        if description=="" then description=txt(call(C_Spell and C_Spell.GetSpellDescription,id)) end
    end
    if description=="" and compare=="" then
        return item and "Item details loading…" or "Item details unavailable."
    end
    return compare..(compare~="" and description~="" and "\n\n" or "")..description
end
local prof={sel=nil,offset=0,cat=nil,onlyMake=false,log={},open=nil}
local function craftProgress(job,now)
    local elapsed=job.started and math.max(0,math.min(now-job.started,job.duration)) or 0
    local each=job.duration and elapsed/job.duration or 0
    local done=math.min(job.count,job.completed+each)
    local left=job.duration and math.max(0,(job.count-done)*job.duration) or nil
    return each,done,left
end
local function craftBar(parent,y,height,r,g,b)
    local bar=CreateFrame("StatusBar",nil,parent)
    bar:SetPoint("TOPLEFT",0,y); bar:SetSize(576+C.pageExtra(),height)
    C.fill(bar,.09,.13,.16)
    bar:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
    bar:SetStatusBarColor(r,g,b,1)
    bar:SetMinMaxValues(0,1); bar:SetValue(0)
    return bar
end
local function tickCraft(progress)
    local job=progress.job
    local each,done,left=craftProgress(job,GetTime())
    progress.total:SetValue(job.count>1 and 1-done/job.count or done)
    progress.each:SetValue(each)
    local remaining=left and ("   %.1fs"):format(left) or ""
    local label=job.count>1 and ("%s   %d/%d"):format(job.name,job.completed,job.count) or job.name
    local text=label..remaining
    if progress.text~=text then progress.text=text; progress.label:SetText(text) end
end
function prof:syncCraftProgress()
    local progress=self.progress
    local job=self.batch
    progress.job=job
    progress:SetShown(job~=nil)
    self.status:SetShown(job==nil)
    if C.layoutToasts then C.layoutToasts() end
    if not job then C.animate(progress,nil); return end
    progress.each:SetShown(job.count>1)
    tickCraft(progress)
    C.animate(progress,tickCraft)
end
function prof:endCraft(job)
    if self.batch~=job then return end
    self.batch=nil
    self:syncCraftProgress()
    if C.currentPage and C.currentPage()=="professions" then C.refresh() end
end
local ROWS=6
function prof:build(frame)
    -- (wide: the list and the recipe each get half the room)
    local wide=C.pageExtra()
    local half=math.floor(wide/2)
    self.nameW=240+half
    -- professions: a secure button each (casting the profession opens it)
    self.pbtn={}
    for i=1,6 do
        local b=CreateFrame("Button","ThorCompanionProfOpen"..i,frame,"SecureActionButtonTemplate")
        b:SetSize(188+math.floor(wide/3),34); b:SetPoint("TOPLEFT",((i-1)%3)*(194+math.floor(wide/3)),-math.floor((i-1)/3)*36)
        b:RegisterForClicks("AnyUp","AnyDown")
        b.bg=C.chromeFill(b,"button")
        C.dress(b.bg,"dark"); C.chrome(b.bg,"button")
        b.icon=b:CreateTexture(nil,"ARTWORK"); b.icon:SetSize(26,26); b.icon:SetPoint("LEFT",4,0)
        b.icon:SetTexCoord(.08,.92,.08,.92)
        b.name=C.label(b,12,{.92,.95,.98}); b.name:SetPoint("TOPLEFT",34,-4); b.name:SetWidth(149+math.floor(wide/3)); b.name:SetJustifyH("LEFT")
        b.skill=C.label(b,10,{.62,.69,.75}); b.skill:SetPoint("TOPLEFT",34,-19)
        b.bar=b:CreateTexture(nil,"ARTWORK"); b.bar:SetColorTexture(.3,.6,.85,1); b.bar:SetPoint("BOTTOMLEFT",34,3); b.bar:SetHeight(2)
        b:HookScript("OnClick",function(_,_,down)
            if not b.prof or down then return end
            if self.view~=b.prof then self.sel,self.cat,self.offset=nil,nil,0 end
            self.view=b.prof
            if b.line and not b.secureSpell and not GATHER[b.prof] and not combat() then
                local live=craftingWindow() and readOpen()
                if not live or live.name~=b.prof then
                    self.keepSelection=b.prof
                    call(T and T.OpenTradeSkill,b.line)
                end
            end
            C.refresh()
        end)
        self.pbtn[i]=b
    end
    -- filters
    self.catBtn,_,self.catLabel=C.button(frame,"All categories",150,26,function()
        local cats=self.cats or {}
        local idx=0
        for i,c in ipairs(cats) do if c==self.cat then idx=i end end
        idx=idx+1
        self.cat=cats[idx]; self.offset=0; C.refresh()
    end)
    self.catBtn:SetPoint("TOPLEFT",0,-76)
    self.makeBtn,self.makeBg,self.makeLabel=C.button(frame,"Can make",90,26,function() self.onlyMake=not self.onlyMake; self.offset=0; C.refresh() end)
    self.makeBtn:SetPoint("TOPLEFT",154,-76)
    self.guideBtn,self.guideBg=C.button(frame,"Leveling",90,26,function()
        self.guide=not self.guide
        self.sel,self.offset=nil,0
        C.refresh()
    end)
    self.guideBtn:SetPoint("TOPLEFT",248,-76)
    self.nativeBtn,_,self.nativeLabel=C.button(frame,"Game window",126,26,function()
        self.native=not self.native
        C.hideGameFrames()
        C.refresh()
    end)
    self.nativeBtn:SetPoint("TOPRIGHT",0,-76)
    -- gathering tracking (Find Herbs, Find Minerals): the spell itself,
    -- cast by a secure button; lit while it's the minimap's tracking
    self.track={}
    for i,id in ipairs({2383,2580}) do
        local b=CreateFrame("Button","ThorCompanionTrack"..i,frame,"SecureActionButtonTemplate")
        b:SetSize(44,26); b:SetPoint("TOPLEFT",346+(i-1)*48,-76)
        b:RegisterForClicks("AnyUp","AnyDown")
        b:SetAttribute("type","spell"); b:SetAttribute("spell",id)
        b.bg=C.chromeFill(b,"button")
        C.dress(b.bg,"dark"); C.chrome(b.bg,"button")
        b.icon=b:CreateTexture(nil,"ARTWORK"); b.icon:SetSize(22,22); b.icon:SetPoint("CENTER")
        b.icon:SetTexCoord(.08,.92,.08,.92)
        b.icon:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or "Interface/Icons/INV_Misc_QuestionMark")
        b:HookScript("OnClick",function() C_Timer.After(.3,function() C.refresh() end) end)
        b.id=id
        b:Hide()
        self.track[i]=b
    end
    -- recipes
    self.rows={}
    for i=1,ROWS do
        local r=CreateFrame("Button",nil,frame)
        r:SetSize(338+half,32); r:SetPoint("TOPLEFT",0,-106-(i-1)*34)
        r:RegisterForClicks("AnyUp")
        r.bg=C.chromeFill(r,"row")
        r.icon=r:CreateTexture(nil,"ARTWORK"); r.icon:SetSize(26,26); r.icon:SetPoint("LEFT",3,0)
        r.icon:SetTexCoord(.08,.92,.08,.92)
        r.name=C.label(r,12,{.92,.95,.98}); r.name:SetPoint("LEFT",40,0); r.name:SetWidth(self.nameW); r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.n=C.label(r,12,{.6,.87,.61}); r.n:SetPoint("RIGHT",-8,0); r.n:SetJustifyH("RIGHT")
        local index=i
        r:SetScript("OnClick",function() local e=self.shown and self.shown[self.offset+index]; if e then self.sel=e.id; self:openLive(); C.refresh() end end)
        self.rows[i]=r
    end
    local function step(delta)
        self.offset=math.max(0,self.offset+delta)
        C.refresh()
    end
    self.prev=C.button(frame,"Previous",106,30,function() step(-ROWS) end)
    self.prev:SetPoint("TOPLEFT",0,-314)
    self.next=C.button(frame,"Next",106,30,function() step(ROWS) end)
    self.next:SetPoint("TOPLEFT",232+half,-314)
    self.range=C.label(frame,12)
    self.range:SetPoint("TOPLEFT",116+half/2,-322)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel",function(_,d) step(-d*3) end)
    -- the recipe
    local d=CreateFrame("Frame",nil,frame)
    d:SetPoint("TOPLEFT",346+half,-106); d:SetSize(230+half,238)
    C.windowSection(d,40)
    self.dIcon=d:CreateTexture(nil,"ARTWORK"); self.dIcon:SetSize(36,36); self.dIcon:SetPoint("TOPLEFT",6,-6)
    self.dIcon:SetTexCoord(.08,.92,.08,.92)
    self.dName=C.label(d,13,{.92,.95,.98}); self.dName:SetPoint("TOPLEFT",48,-6); self.dName:SetWidth(176+half); self.dName:SetJustifyH("LEFT")
    if self.dName.SetMaxLines then self.dName:SetMaxLines(2) end
    self.resultTab,self.resultBg=C.button(d,"Item",106+half/2,22,function()
        self.detailMode="item"; C.refresh()
    end)
    self.resultTab:SetPoint("TOPLEFT",6,-44)
    self.materialTab,self.materialBg=C.button(d,"Materials",106+half/2,22,function()
        self.detailMode="materials"; C.refresh()
    end)
    self.materialTab:SetPoint("TOPLEFT",118+half/2,-44)
    local scroll=CreateFrame("ScrollFrame",nil,d)
    scroll:SetPoint("TOPLEFT",6,-71)
    scroll:SetSize(218+half,65)
    scroll:EnableMouse(true)
    scroll:EnableMouseWheel(true)
    local body=CreateFrame("Frame",nil,scroll)
    body:SetSize(216+half,1)
    scroll:SetScrollChild(body)
    self.dInfo=C.label(body,11,{.75,.8,.84})
    self.dInfo:SetPoint("TOPLEFT"); self.dInfo:SetWidth(216+half)
    self.dInfo:SetWordWrap(true)
    self.detailScroll,self.detailBody=scroll,body
    local function move(y)
        scroll:SetVerticalScroll(math.max(0,math.min(y,body:GetHeight()-scroll:GetHeight())))
    end
    scroll:SetScript("OnMouseWheel",function(_,delta) move(scroll:GetVerticalScroll()-delta*34) end)
    scroll:SetScript("OnMouseDown",function(f,button)
        if button~="LeftButton" then return end
        local _,y=GetCursorPosition()
        local start=f:GetVerticalScroll()
        f:SetScript("OnUpdate",function()
            local _,now=GetCursorPosition()
            move(start+(now-y)/f:GetEffectiveScale())
        end)
    end)
    local function stop(f) f:SetScript("OnUpdate",nil) end
    scroll:SetScript("OnMouseUp",stop)
    scroll:SetScript("OnHide",stop)
    self.quantity=5
    self.qtyMinus=C.button(d,"−",34,25,function() self.quantity=math.max(1,self.quantity-1); C.refresh() end)
    self.qtyMinus:SetPoint("BOTTOMLEFT",6,74)
    self.qtyPlus=C.button(d,"+",34,25,function() self.quantity=math.min(999,self.quantity+1); C.refresh() end)
    self.qtyPlus:SetPoint("BOTTOMRIGHT",-6,74)
    for _,b in ipairs({self.qtyMinus,self.qtyPlus,self.catBtn,self.makeBtn,self.guideBtn}) do
        b:HookScript("OnMouseDown",function() self:tap(function() self:openLive() end) end)
    end
    self.qtyText=C.label(d,12)
    self.qtyText:SetPoint("BOTTOM",0,80)
    self.craftRequirement=C.label(d,12,{1,.78,.45})
    self.craftRequirement:SetPoint("BOTTOMLEFT",6,40)
    self.craftRequirement:SetWidth(218+half)
    self.craftRequirement:SetJustifyH("LEFT")
    self.craftRequirement:SetWordWrap(true)
    self.craftRequirement:Hide()
    self.acts={}
    for i,a in ipairs({{"Create 1",1},{"Create 5","quantity"},{"Create all","all"},{"Track",nil}}) do
        local col,row=(i-1)%2,math.floor((i-1)/2)
        local b,bg,l=C.button(d,a[1],106+half/2,30,function() self:tap(function() self:act(a[2],a[1]) end) end)
        -- (the profession opens as the finger lands, so it's usually open
        -- when it lifts and the same tap can craft)
        if i<=3 then b:HookScript("OnMouseDown",function() self:tap(function() self:openLive() end) end) end
        b:SetPoint("BOTTOMLEFT",6+col*(112+half/2),40-row*34)
        l:SetFont(STANDARD_TEXT_FONT,12,"")
        if i<=3 then C.chrome(bg,"craft") end
        self.acts[i]={b=b,bg=bg,l=l}
    end
    self.stop,_,self.stopLabel=C.button(d,"Stop",218+half,30,function()
        call(T and T.StopRecipeRepeat or SpellStopCasting)
        if self.batch then self:endCraft(self.batch) else C.refresh() end
    end)
    self.stop:SetPoint("BOTTOMLEFT",6,40)
    self.status=C.label(frame,12,{.75,.8,.84}); self.status:SetPoint("TOPLEFT",2,-353); self.status:SetWidth(560); self.status:SetJustifyH("LEFT")
    local progress=CreateFrame("Frame",nil,frame)
    progress:SetPoint("TOPLEFT",0,-353); progress:SetSize(576+wide,38)
    progress.total=craftBar(progress,0,23,.70,.47,.16)
    progress.each=craftBar(progress,-26,9,.29,.69,.8)
    progress.label=C.label(progress.total,13)
    progress.label:SetFont(STANDARD_TEXT_FONT,13,"OUTLINE")
    progress.label:SetPoint("CENTER")
    progress:Hide()
    self.progress=progress
end
-- whether a tracking spell is the minimap's tracking now
local function tracking(id)
    local M=C_Minimap
    local name=C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    if not (M and M.GetNumTrackingTypes and M.GetTrackingInfo and name) then return false end
    for i=1,(call(M.GetNumTrackingTypes) or 0) do
        local info=call(M.GetTrackingInfo,i)
        if type(info)=="table" and info.name==name then return info.active and true or false end
    end
    return false
end
function prof:recipeByID(id)
    for _,r in ipairs(self.data and self.data.recipes or {}) do if r.id==id then return r end end
end
function prof:current()
    for _,r in ipairs(self.list or {}) do if r.id==self.sel then return r end end
end
function C.professionsOwnNative()
    local frame=prof.frame
    return frame and frame:IsVisible() and not prof.native
        and (not craftingWindow() or prof.data and prof.data.live)
end
local function tradeSkillLine(plist,name,recipes,recipeID)
    for _,p in ipairs(plist or {}) do
        if p.name==name and p.line then return p.line end
    end
    local id=recipeID or (recipes and recipes[1] and recipes[1].id)
    if id and T and T.GetTradeSkillLineForRecipe then
        local recipeLine,_,parentLine=call(T.GetTradeSkillLineForRecipe,id)
        return num(parentLine) or num(recipeLine)
    end
end
-- What happened to each Create, for when one doesn't start: written to
-- ThorCompanionAccountDB.craftLog on /reload.
local inTap=false
local function note(text)
    local account=ThorCompanionAccountDB or {}; ThorCompanionAccountDB=account
    local log=account.craftLog or {}; account.craftLog=log
    log[#log+1]=("%.2f %s%s"):format(GetTime() or 0,inTap and "(tap) " or "",text)
    while #log>80 do table.remove(log,1) end
end
-- Runs fn as part of a real tap (the game only crafts in one).
function prof:tap(fn)
    inTap=true
    local ok,err=pcall(fn)
    inTap=false
    if not ok then error(err,0) end
end
-- Opens the shown profession in the game. Opening one is a cast, so it only
-- works while a tap is being handled, never from a timer or an event. Not
-- twice in a row: casting it again closes it.
function prof:openLive()
    local data=self.data
    local name=data and data.name
    if not name or GATHER[name] or combat() or not (T and T.OpenTradeSkill) then
        note("can't open "..tostring(name)..(combat() and " in combat" or ""))
        return false
    end
    local live=(self.open or craftingWindow()) and readOpen() or nil
    if live and live.name==name then return true end
    -- (open already, its list still loading: opening it again would close it)
    if not live and self.open and self.openedName==name then return true end
    local now=GetTime() or 0
    if self.openedName==name and now-(self.openedAt or 0)<1.5 then return true end
    local line=tradeSkillLine(professions(),name,data.recipes)
    if not line then note("no skill line for "..name) return false end
    self.openedName,self.openedAt=name,now
    self.keepSelection=name
    local opened=call(T.OpenTradeSkill,line)
    note("open "..name..": "..(C.readable(opened) and tostring(opened) or "?"))
    return true
end
function prof:runPendingCraft()
    local p=self.pendingCraft
    if not p then return false end
    if (GetTime() or 0)>(p.untilAt or 0) then self.pendingCraft=nil; return false end
    if combat() then return false end
    local live=(self.open or craftingWindow()) and readOpen() or nil
    if not (live and live.name==p.name) then return false end
    for _,known in ipairs(live.recipes or {}) do
        if known.id==p.id then
            self.pendingCraft=nil
            -- (a craft sent after the tap is blocked by the game: seen as
            -- ADDON_ACTION_BLOCKED in the log)
            if inTap then self:act(p.n,p.label)
            else self.msg=p.name.." is open. Tap Create." end
            return true
        end
    end
    return false
end
function prof:act(n,label)
    local choice=self:current()
    if not choice then return end
    local r=choice.first and choice.recipe or not choice.first and choice
    if not r then return end
    if label=="Track" then
        local on=T and T.IsRecipeTracked and call(T.IsRecipeTracked,r.id,false)
        call(T and T.SetRecipeTracked,r.id,not on,false)
        self.msg=(on and "Stopped tracking " or "Tracking ")..r.name.."."
        C.refresh() return
    end
    if combat() then self.msg="Not in combat." C.refresh() return end
    local live=(self.open or craftingWindow()) and readOpen() or nil
    local available,early
    if live and self.data and live.name==self.data.name then
        for _,known in ipairs(live.recipes) do if known.id==r.id then available=known; break end end
    end
    if not available then
        local name=self.data and self.data.name
        local asked=(not live or live.name~=name) and self:openLive()
        -- The game opens it within the tap, but its list comes a moment
        -- later, when crafting is no longer allowed. So the saved recipe is
        -- crafted now, without waiting for the list.
        if asked and inTap and self.open then
            local fresh=readOpen()
            if not fresh then available,early=r,true
            elseif fresh.name==name then
                for _,known in ipairs(fresh.recipes) do if known.id==r.id then available=known; break end end
            end
        end
        if available then
            note(early and "open, list not here yet" or "open with its list")
        elseif asked then
            self.pendingCraft={name=name,id=r.id,n=n,label=label,untilAt=(GetTime() or 0)+5}
            -- (still in the tap: crafts at once when the list is there already)
            if self:runPendingCraft() then return end
            self.msg="Opening "..name.."..."
        else
            self.msg="Open "..(name or "the profession").." to craft."
        end
        if not available then C.refresh() return end
    end
    self.pendingCraft=nil
    r=available
    if r.needsTarget then
        self.native=true
        C.hideGameFrames()
        call(T.OpenRecipe,r.id)
        self.msg="Choose the target item in the game window."
        C.refresh()
        return
    end
    -- (the game's own count is only right once the list is there)
    local can=not early and num(call(T.GetCraftableCount,r.id)) or makeable(r) or 0
    if n=="all" then n=can elseif n=="quantity" then n=self.quantity end
    n=math.min(n,can)
    if n<1 then self.msg="Not enough reagents." C.refresh() return end
    if not (T and T.CraftRecipe) then return end
    if self.batch then
        -- (one the game never started doesn't stand in the way of a new tap)
        local old=self.batch
        if old.guid or old.completed>0 or (GetTime() or 0)-(old.at or 0)<.5 then return end
        self.batch=nil
    end
    local job={id=r.id,name=r.name,count=n,completed=0,at=GetTime() or 0}
    self.batch=job
    local ok,why=pcall(T.CraftRecipe,r.id,n)
    note(("craft %s x%d, window %s%s"):format(r.name,n,craftingWindow() and "up" or "not up",ok and "" or ": "..tostring(why)))
    if not ok then
        self.msg="The game could not start this craft."
        self:endCraft(job)
        return
    end
    C_Timer.After(early and .7 or 2,function()
        if self.batch==job and not job.guid and job.completed==0 then
            note("not started")
            self.msg="The game didn't start it. Tap Create again."
            self:endCraft(job)
        end
    end)
    C.refresh()
end
-- A trainer can close the native trade skill window, leaving the companion
-- with its old snapshot. Reopen the selected profession on the next visit.
local trainerRefresh,autoOpened={},{}
function C.refreshProfessionsAfterTrainer()
    for _,p in ipairs(professions()) do
        if not GATHER[p.name] then trainerRefresh[p.name]=true end
    end
end

-- The Professions button (Character tab): the page, and the profession
-- itself opened in the same tap, so Create works at the first tap.
function C.openProfession()
    local plist=professions()
    local name=prof.view or (plist[1] and plist[1].name)
    note("Professions button")
    -- (the refresh below needn't try from its timers)
    if name then autoOpened[name]=true; trainerRefresh[name]=nil end
    if C.selectPage("professions",true)==false then return end
    prof:tap(function() prof:openLive() end)
end
function prof:refresh()
    if not C.db then return end
    if C.currentPage and C.currentPage()~="professions" then autoOpened={} end
    -- professions on top
    local plist=professions()
    if not combat() then
        for i,b in ipairs(self.pbtn) do
            local p=plist[i]
            if p then
                b.prof,b.line=p.name,p.line
                b.secureSpell=p.spell and not GATHER[p.name] and not (p.line and T and T.OpenTradeSkill)
                if b.secureSpell then b:SetAttribute("type","spell"); b:SetAttribute("spell",p.spell)
                else b:SetAttribute("type",nil); b:SetAttribute("spell",nil) end
                b:Show()
            else b:Hide() end
        end
    end
    -- what's shown: the open profession, else the one picked, else the first kept
    local live=(self.open or craftingWindow()) and readOpen() or nil
    if live and not self.view then self.view=live.name end
    local db=cacheDb()
    local data=live and (not self.view or live.name==self.view) and live or nil
    if not data then
        local name=self.view or (plist[1] and plist[1].name)
        local cached=name and db[name]
        for _,p in ipairs(plist) do
            if p.name==name then
                data={name=name,skill=p.skill or (cached and cached.skill),max=p.max or (cached and cached.max),
                    recipes=cached and cached.recipes or {},live=false,cached=cached~=nil}
                break
            end
        end
    end
    self.data=data
    if data and trainerRefresh[data.name] then
        local name=data.name
        if data.live then
            trainerRefresh[name]=nil
        elseif not combat() and T and T.OpenTradeSkill then
            local line=tradeSkillLine(plist,name,data.recipes)
            if line then
                trainerRefresh[name]=nil
                C_Timer.After(0,function()
                    if C.currentPage()=="professions" and self.data and self.data.name==name and not combat() then
                        self.refreshingTrainerRecipeList=name
                        call(T.OpenTradeSkill,line)
                        C_Timer.After(1,function()
                            if self.refreshingTrainerRecipeList==name then self.refreshingTrainerRecipeList=nil end
                        end)
                    else
                        trainerRefresh[name]=true
                    end
                end)
            end
        end
    elseif data and not data.live and not GATHER[data.name] and not autoOpened[data.name]
        and not combat() and T and T.OpenTradeSkill and C.currentPage and C.currentPage()=="professions" then
        local name=data.name
        local line=tradeSkillLine(plist,name,data.recipes)
        if line then
            autoOpened[name]=true
            C_Timer.After(0,function()
                if C.currentPage and C.currentPage()=="professions" and self.data and self.data.name==name
                    and not self.data.live and not combat() then
                    self.keepSelection=name
                    call(T.OpenTradeSkill,line)
                end
            end)
        end
    end
    for i,b in ipairs(self.pbtn) do
        local p=plist[i]
        if p then
            b.icon:SetTexture(p.icon)
            b.name:SetText(p.name)
            b.skill:SetText((p.skill or "?").."/"..(p.max or "?")..(GATHER[p.name] and "  · gathering" or ""))
            b.bar:SetWidth(math.max(1,102*((p.skill or 0)/math.max(1,p.max or 1))))
            local on=data and data.name==p.name
            C.chrome(b.bg,on and "active" or "choice")
        end
    end
    local list=data and data.recipes or {}
    local hint=data and rankHint(data) or ""
    local currentStep
    if self.guide then
        local route,index,xe=routeRecipes(data)
        if route then
            list,currentStep=route,index
            if xe then hint="XE QoL guide"..(hint~="" and (" · "..hint) or "") end
            if not self.sel then self.sel=list[index].id; self.offset=math.max(0,index-2) end
        else
            list=data and data.skill and data.max and data.skill>=data.max and {} or rankRecipes(list)
        end
    end
    self.list=list
    C.chrome(self.guideBg,self.guide and "active" or "choice")
    local native=_G.ProfessionsFrame or _G.TradeSkillFrame
    self.nativeBtn:SetShown(native and native:IsShown() and true or false)
    self.nativeLabel:SetText(self.native and "Companion" or "Game window")
    -- categories
    local cats,seen={},{}
    for _,r in ipairs(list) do if not seen[r.cat] then seen[r.cat]=true; cats[#cats+1]=r.cat end end
    self.cats=cats
    if self.cat and not seen[self.cat] then self.cat=nil end
    self.catLabel:SetText(self.cat or "All categories")
    C.chrome(self.makeBg,self.onlyMake and "active" or "choice")
    local shown={}
    for _,r in ipairs(list) do
        local n=makeable(r.recipe or (not r.first and r) or {})
        if (not self.cat or r.cat==self.cat) and (not self.onlyMake or (n or 0)>0) then shown[#shown+1]=r end
    end
    self.shown=shown
    if self.offset>math.max(0,#shown-ROWS) then self.offset=math.max(0,#shown-ROWS) end
    if not self:current() then self.sel=shown[1] and shown[1].id or nil end
    self.prev:SetShown(self.offset>0)
    self.next:SetShown(self.offset+ROWS<#shown)
    self.range:SetText(#shown>0 and (self.offset+1).."–"..math.min(self.offset+ROWS,#shown).." / "..#shown or "")

    for i,row in ipairs(self.rows) do
        local r=shown[self.offset+i]
        if r then
            row.icon:SetTexture(r.icon or 134400)
            local c=DIFF[r.diff] or DIFF[3]
            if r.done then c={.59,.66,.69}
            elseif r.first and list[currentStep]==r then c={.48,.88,1} end
            row.name:SetWidth(r.first and self.nameW-20 or self.nameW)
            row.name:SetText(r.first and (r.first.."–"..r.last.."  "..r.name) or r.name)
            row.name:SetTextColor(c[1],c[2],c[3])
            local n=makeable(r)
            row.n:SetText(r.first and (r.done and "Done" or r.crafts and "≈"..r.crafts or "—") or (n and n>0 and ("x"..n) or ""))
            local s=r.id==self.sel
            C.chrome(row.bg,s and "rowSelected" or "row")
            row:Show()
        else row:Hide() end
    end
    -- the recipe
    local r=self:current()
    self.dIcon:SetTexture(r and r.icon or nil)
    self.dName:SetText(r and r.name or (data and data.name or "Professions"))
    local lines={}
    if r then
        if r.first then
            lines[1]=("Skill %d–%d"):format(r.first,r.last)
            if r.crafts and not r.done then
                local label=r==list[currentStep] and data.skill and data.skill>=r.first and "crafts left" or "crafts"
                lines[1]=lines[1]..(" · about %d %s"):format(r.crafts,label)
            elseif not r.done then
                lines[2]="Recipe turns grey before the end of this bracket."
            end
            if r.done then lines[2]="|cff8b98a3Bracket complete|r"
            elseif r==list[currentStep] and data.skill and data.skill>=r.first then lines[#lines+1]="|cff83dcf5Current bracket|r" end
            if r.note then lines[#lines+1]=r.note end
        elseif self.guide and r==list[1] then lines[1]="|cff83dcf5Recommended skill-up|r" end
        for _,g in ipairs(r.reagents or {}) do
            local have=count(g.item)
            local need=g.need*(r.crafts and r.crafts>0 and r.crafts or 1)
            lines[#lines+1]=(have>=need and "|cff70d070" or "|cffe06050")..have.."/"..need.."|r  "..itemName(g.item)
        end
        local recipeID=r.recipe and r.recipe.id or not r.first and r.id
        if recipeID and data and data.live and T then
            local req=T.GetRecipeRequirements and call(T.GetRecipeRequirements,recipeID)
            for _,q in ipairs(type(req)=="table" and req or {}) do
                lines[#lines+1]=(q.met and "|cff8b98a3" or "|cffe06050").."Needs "..txt(q.name).."|r"
            end
            local cd=T.GetRecipeCooldown and num(call(T.GetRecipeCooldown,recipeID))
            if cd and cd>0 then lines[#lines+1]="|cffe0c060Cooldown: "..SecondsToTime(cd).."|r" end
        end
        local diffName=recipeID and ({[0]="Sure skill-up","Likely skill-up","Maybe a skill-up","No skill-up"})[r.diff]
        if diffName then lines[#lines+1]="|cff8b98a3"..diffName.."|r" end
    end
    if not r then
        if data and GATHER[data.name] then lines[1]="Gather at nodes that still give skill points."
        elseif not data then lines[1]="Learn a profession from a trainer."
        elseif not data.live and not data.cached then lines[1]="Open this profession to load its recipes."
        elseif self.guide then lines[1]="No learned recipes currently grant skill points."
        else lines[1]="No recipes to display." end
    end
    local result=r and self.detailMode~="materials"
    self.resultTab:SetShown(r~=nil)
    self.materialTab:SetShown(r~=nil)
    C.chrome(self.resultBg,result and "active" or "choice")
    C.chrome(self.materialBg,result and "choice" or "active")
    local details=result and resultText(r.recipe or r) or table.concat(lines,"\n")
    if result and r.recipe and details=="Item details unavailable." then details=resultText(r) end
    self.dInfo:SetText(details)
    self.detailBody:SetHeight(math.max(1,self.dInfo:GetStringHeight()))
    if self.detailScroll.UpdateScrollChildRect then self.detailScroll:UpdateScrollChildRect() end
    local key=r and (tostring(r.id)..":"..tostring(self.detailMode)) or ""
    if self.detailKey~=key then
        self.detailKey=key
        self.detailScroll:SetVerticalScroll(0)
    else
        local max=math.max(0,self.detailBody:GetHeight()-self.detailScroll:GetHeight())
        self.detailScroll:SetVerticalScroll(math.min(max,self.detailScroll:GetVerticalScroll()))
    end
    for _,b in ipairs(self.track or {}) do
        local known=(IsPlayerSpell and IsPlayerSpell(b.id)) or (IsSpellKnown and IsSpellKnown(b.id))
            or (C_SpellBook and call(C_SpellBook.IsSpellKnown,b.id))
        if not InCombatLockdown() then b:SetShown(known and true or false) end
        local on=known and tracking(b.id)
        b.bg:SetColorTexture(on and .13 or .105,on and .27 or .13,on and .35 or .16,1)
    end
    local recasts=T and num(call(T.GetRemainingRecasts)) or 0
    local _,_,_,_,_,_,_,_,castID=call(UnitCastingInfo,"player")
    local crafting=self.batch or (T and call(T.IsRecipeRepeating)) or (recasts and recasts>0)
        or (num(castID) and self:recipeByID(castID))
    local craftRecipe=r and (r.recipe or not r.first and r)
    local requirement
    if r and r.first and not craftRecipe and not crafting then
        requirement="Crafting locked: learn this recipe."
        if r.trainerSkill then
            requirement=requirement..("\n%s trainer · skill %d"):format(data.name,r.trainerSkill)
        elseif r.where then
            requirement=requirement.."\n"..r.where
        end
    end
    self.craftRequirement:SetText(requirement or "")
    self.craftRequirement:SetShown(requirement~=nil)
    for i,a in ipairs(self.acts) do
        a.b:SetShown(craftRecipe and (i==4 or not crafting and (not r.needsTarget or i==1)) and true or false)
    end
    local showQty=craftRecipe and not r.needsTarget and not crafting and true or false
    self.qtyMinus:SetShown(showQty); self.qtyPlus:SetShown(showQty); self.qtyText:SetShown(showQty)
    if showQty then self.qtyText:SetText("Quantity: "..self.quantity) end
    if craftRecipe then
        self.acts[1].l:SetText(r.needsTarget and "Choose target" or "Create 1")
        self.acts[2].l:SetText("Create "..self.quantity)
        local on=T and T.IsRecipeTracked and call(T.IsRecipeTracked,craftRecipe.id,false)
        self.acts[4].l:SetText(on and "Untrack" or "Track")
    end
    self.stop:SetShown(crafting and true or false)
    if crafting then
        local left=T.GetRecipeRepeatCount and num(call(T.GetRecipeRepeatCount))
        self.stopLabel:SetText("Stop"..(left and left>0 and ("  ("..left.." left)") or ""))
    end
    local status=self.msg
    if not status then
        if self.guide and hint~="" then status=hint
        elseif self.log[1] then status="Made "..table.concat(self.log,", ")
        elseif data and data.cached then status="Cached recipes. Open "..data.name.." to update the list or craft."
        elseif not data then status="Tap a profession to open it." end
    end
    self.status:SetText(status or ""); self.msg=nil
    self:syncCraftProgress()
end
function prof:craftEvent(event,guid,id)
    local job=self.batch
    if not job or id~=job.id then return end
    if not C.readable(guid) or not guid then return end
    if event=="UNIT_SPELLCAST_START" then
        local _,_,_,startMS,endMS=call(UnitCastingInfo,"player")
        local start,finish=num(startMS),num(endMS)
        if start and finish and finish>start then
            job.started,job.duration=start/1000,(finish-start)/1000
        else
            local spell=C_Spell and call(C_Spell.GetSpellInfo,id)
            local duration=type(spell)=="table" and num(spell.castTime)
            job.duration=(duration and duration>0 and duration/1000) or job.duration
            if job.duration then job.started=GetTime() end
        end
        if not job.guid then note("started") end
        job.guid=guid
    elseif event=="UNIT_SPELLCAST_SUCCEEDED" and guid~=job.completedGUID then
        if guid~=job.guid then return end
        job.completed=job.completed+1
        job.completedGUID=guid
        job.started=nil
        local completed=job.completed
        C_Timer.After(completed>=job.count and .2 or 1.5,function()
            if job.completed==completed and job.guid==guid then self:endCraft(job) end
        end)
    elseif (event=="UNIT_SPELLCAST_INTERRUPTED" or event=="UNIT_SPELLCAST_FAILED") and job.guid==guid then
        self:endCraft(job)
    elseif event=="UNIT_SPELLCAST_STOP" and job.guid==guid then
        C_Timer.After(.3,function()
            if job.guid==guid and job.completedGUID~=guid then self:endCraft(job) end
        end)
    end
end
C.register("professions","Professions",prof,true)

-- open with the game's profession window, back when it closes
local back,returnPending
local function rememberPage()
    local cur=C.currentPage and C.currentPage()
    if cur~="professions" then back=cur end
end
local function returnFromProfession()
    returnPending=not C.closeTemporaryPage("professions",back)
    if not returnPending then back=nil end
end
local hookedBook
local function hookProfessionBook()
    local native=_G.ProfessionsFrame
    if not (native and native.HookScript) or hookedBook==native then return end
    hookedBook=native
    native:HookScript("OnShow",function()
        if not prof.native and C.beginNativeHandoff then C.beginNativeHandoff("professions") end
        rememberPage()
        returnPending=false
        C.openLater("professions")
    end)
    native:HookScript("OnHide",function()
        prof.native=false
        if not prof.open then returnFromProfession() end
    end)
end
local ev=CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
hookProfessionBook()
for _,e in ipairs({"NEW_RECIPE_LEARNED","TRADE_SKILL_SHOW","TRADE_SKILL_CLOSE","TRADE_SKILL_LIST_UPDATE","TRADE_SKILL_DATA_SOURCE_CHANGED","TRADE_SKILL_NAME_UPDATE","BAG_UPDATE_DELAYED","SKILL_LINES_CHANGED","PLAYER_REGEN_ENABLED","GET_ITEM_INFO_RECEIVED",
    "UI_ERROR_MESSAGE","ADDON_ACTION_BLOCKED","ADDON_ACTION_FORBIDDEN"}) do pcall(ev.RegisterEvent,ev,e) end
for _,e in ipairs({"UNIT_SPELLCAST_START","UNIT_SPELLCAST_STOP","UNIT_SPELLCAST_SUCCEEDED","UNIT_SPELLCAST_INTERRUPTED","UNIT_SPELLCAST_FAILED"}) do
    pcall(ev.RegisterUnitEvent,ev,e,"player")
end
ev:SetScript("OnEvent",function(_,event,arg,castGUID,spellID)
    if event=="UI_ERROR_MESSAGE" or event:match("^ADDON_ACTION_") then
        -- (only what the game says right after a Create)
        local job=prof.batch
        if job and not job.guid then note(event.." "..txt(arg,"?").." "..txt(castGUID,"?")) end
        return
    end
    if event:match("^UNIT_SPELLCAST_") then prof:craftEvent(event,castGUID,num(spellID)) end
    if event=="ADDON_LOADED" or event=="PLAYER_LOGIN" then
        hookProfessionBook()
    elseif event=="PLAYER_REGEN_ENABLED" and returnPending then
        returnFromProfession()
    elseif event=="NEW_RECIPE_LEARNED" then
        local id=num(arg)
        if not id then return end
        local function update()
            local cached=cacheLearnedRecipe(id)
            if C.currentPage and C.currentPage()=="professions" and C.refresh then C.refresh() end
            return cached
        end
        if not update() then C_Timer.After(.5,update) end
    elseif event=="TRADE_SKILL_SHOW" then
        note("game opened it")
        if not prof.native and C.beginNativeHandoff then C.beginNativeHandoff("professions") end
        prof.open=true
        prof.native=false
        local live=readOpen()
        if prof.refreshingTrainerRecipeList then
            prof.cat=nil
            prof.refreshingTrainerRecipeList=nil
        elseif prof.keepSelection and (not live or live.name==prof.keepSelection) then
            prof.keepSelection=nil
        else
            prof.keepSelection=nil
            prof.view,prof.sel,prof.cat,prof.offset=nil,nil,nil,0
        end
        rememberPage()
        returnPending=false
        prof.log={}
        prof:runPendingCraft()
        C.openLater("professions")
    elseif event=="TRADE_SKILL_LIST_UPDATE" or event=="TRADE_SKILL_DATA_SOURCE_CHANGED" then
        prof:runPendingCraft()
        if C.currentPage and C.currentPage()=="professions" and C.refresh then C.refresh() end
    elseif event=="TRADE_SKILL_CLOSE" then
        note("game closed it")
        prof.open=false
        prof.pendingCraft=nil
        prof.openedName=nil
        prof.keepSelection=nil
        if prof.batch then prof:endCraft(prof.batch) end
        prof.data=nil
        returnFromProfession()
        if C.hideGameFrames then C.hideGameFrames() end
    elseif event=="UNIT_SPELLCAST_SUCCEEDED" then
        -- (a recipe made: the last few, newest first)
        local ok,id=pcall(function() return tonumber(spellID) end)
        if not ok or not id then return end
        for _,r in ipairs(prof.list or {}) do
            if r.id==id then
                table.insert(prof.log,1,r.name)
                while #prof.log>3 do table.remove(prof.log) end
                break
            end
        end
        if C.currentPage and C.currentPage()=="professions" and C.refresh then C.refresh() end
    else
        if C.currentPage and C.currentPage()=="professions" and C.refresh then C.refresh() end
    end
end)
