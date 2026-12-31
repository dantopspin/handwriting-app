"""One source for every design token. Screens, boards, JSON and Swift all read this."""
SPACE=[('bind',4,'Lines of one thing','A plan and its small print'),
('pair',8,'A thing and its name','An envelope and “Thank you”'),
('item',12,'Equals in one group','One pen and the next pen'),
('inset',16,'A container and what it holds','Screen edge, card edge'),
('group',24,'One group and the next','Benefits, then plans'),
('section',32,'A new subject','Your letter, then “Write for”'),
('scene',48,'A pause','The end of a list, then the mark')]
S={k:v for k,v,_,_ in SPACE}
RAD=[('paper',4,'Paper, cards, stamps'),('swatch',12,'Small pictures'),('tile',16,'Tiles and choices'),('card',24,'Lists and cards'),('sheet',32,'Sheets')]
R={k:v for k,v,_ in RAD}
SIZE=[('icon',24,'Every line icon'),('touch',44,'Smallest thing to tap'),('button',52,'Main button, list row'),('choice',64,'Plans, toolbar'),('hairline',.5,'Separators'),('ring',2,'The chosen thing')]
Z={k:v for k,v,_ in SIZE}
# role: face, size, Apple line height, weight, italic, Apple text style, job
TYPE=[('display','serif',40,48,600,0,'largeTitle','The screen’s one big line'),('title','serif',28,34,600,0,'title','A screen’s title'),
('heading','serif',22,28,600,0,'title2','A new subject'),('label','serif',20,25,600,0,'title3','Main button, bar title'),
('name','serif',17,22,600,0,'headline','The name of an object'),('voice','serif',17,22,400,1,'body','Describing stationery'),
('body','sans',17,22,400,0,'body','Everything you read or tap'),('note','sans',15,20,400,0,'subheadline','Help under something'),('fine','sans',13,18,400,0,'footnote','Small print')]
Y={t[0]:t for t in TYPE}
# role: light, dark, job
COLOR=[('ground','#F6F6F8','#17181C','Behind lists'),('surface','#FFFFFF','#26272C','Cards and rows'),('well','#E6E6EB','#141519','Sunken areas'),
('text','#000000','#FFFFFF','Main text'),('textQuiet','#5A5B63','#A9AAB3','Second text'),('separator','#DCDCE1','#3B3C43','Lines between rows'),
('action','#1F3F7F','#A9C1F5','What you can tap'),('onAction','#FFFFFF','#0E1B3A','Text on the main button'),
('desk','#DDCFB6','#443121','Wood, average tone'),('onDesk','#2B1F12','#FFFFFF','Text on wood'),('onDeskQuiet','#46341F','#F6F1E9','Second text on wood')]
INK=[('blueBlack','#14213D'),('black','#1B1B1B'),('blue','#1D3FA8'),('claret','#6E1428'),('bottle','#1F3D30'),('sepia','#5A3A1E')]
PAPER=[('ivory','#FFFEFA','#FAF6EC'),('white','#FFFFFF','#FAFAF9'),('cream','#FBF3DC','#F5EACB'),('blush','#FBE9E7','#F6E0DD'),('sky','#E9F1FA','#DDE8F5'),('sage','#EAF1E6','#DEE8D9'),('kraft','#D9BE96','#CDAF83'),('grey','#F6F6F4','#EFEFEC')]
CLOTH=[('thankYou','#2C4A86','#101E40'),('love','#94304A','#3B0713')]
METAL=[('nibLight','#F2DFA6'),('nibDark','#8D7234'),('wax','#841B34')]
# name: y1 blur1 a1 / y2 blur2 a2 , job
DEPTH=[('rest',1,2,.16,4,8,.10,'Paper lying flat'),('control',1,2,.10,4,12,.14,'Buttons over the desk'),('lifted',2,4,.28,12,24,.30,'The letter in your hands')]
MOTION=[('tap',.15,'A press answers'),('change',.25,'A choice changes'),('travel',.4,'A page or sheet moves'),('unfold',.6,'An envelope opens')]
