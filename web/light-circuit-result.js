const width = 1000;
const height = 560;
const artwork = '/web/art/light-circuit-station.webp';
const font = (size,weight = 600) => `${weight} ${size}px system-ui, sans-serif`;

function roundedPanel(context,x,y,w,h,fill,stroke) {
  context.beginPath();
  if (typeof context.roundRect === 'function') context.roundRect(x,y,w,h,15);
  else context.rect(x,y,w,h);
  context.fillStyle = fill;
  context.fill();
  context.strokeStyle = stroke;
  context.stroke();
}

function text(context,value,x,y,{size,weight,color,maxWidth = width-x} = {}) {
  context.font = font(size,weight);
  context.fillStyle = color;
  context.fillText(value,x,y,maxWidth);
}

async function drawStation(context) {
  const image = new Image();
  image.src = artwork;
  try {
    await image.decode();
    const scale = Math.max(width/image.width,height/image.height);
    context.drawImage(image,width-image.width*scale,(height-image.height*scale)/2,image.width*scale,image.height*scale);
  } catch {
    context.fillStyle = '#122c40';
    context.fillRect(0,0,width,height);
  }
  const shade=context.createLinearGradient(0,0,width,0);
  shade.addColorStop(0,'#0a1427');
  shade.addColorStop(.52,'#0e2032de');
  shade.addColorStop(1,'#11273c3d');
  context.fillStyle = shade;
  context.fillRect(0,0,width,height);
}

export async function downloadCircuitResult({dayLabel, moves, time, hints, fileName}) {
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('Canvas unavailable');

  await drawStation(context);
  const footer = context.createLinearGradient(0,265,0,height);
  footer.addColorStop(0,'#07152200');
  footer.addColorStop(1,'#081624');
  context.fillStyle=footer;
  context.fillRect(0,265,width,height-265);
  roundedPanel(context,24,24,width-48,height-48,'#04102039','#7fcdd184');

  text(context,'SKYLON',55,86,{size:31,weight:850,color:'#def9fd'});
  text(context,'Световой контур',55,182,{size:68,weight:850,color:'#f9fff8',maxWidth:745});
  text(context,dayLabel,58,224,{size:29,color:'#b3dce8',maxWidth:785});

  roundedPanel(context,55,254,265,47,'#245442d4','#8deecd');
  text(context,'Контур замкнут',72,286,{size:23,weight:760,color:'#dcffed'});

  const values = [['Ходы',String(moves)],['Время',time],['Подсказки',String(hints)]];
  for (const [index,[label,value]] of values.entries()) {
    const x = 55 + index*302;
    roundedPanel(context,x,330,286,125,'#132943af','#88b7d378');
    text(context,label,x+20,367,{size:22,color:'#b4cedc'});
    text(context,value,x+20,426,{size:48,weight:800,color:index===0?'#ffe3ad':'#edfff8',maxWidth:240});
  }

  const host=location.hostname;
  text(context,host,55,506,{size:19,color:'#a2c2d1',maxWidth:890});

  const blob = await new Promise(resolve => canvas.toBlob(resolve,'image/png'));
  if (!blob) throw new Error('Result image unavailable');
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = fileName+'.png';
  document.body.append(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(url),15000);
}
